<#
.SYNOPSIS
    Respaldo logico de Food Store en formato custom (pg_dump -Fc).

.DESCRIPTION
    Genera un respaldo restaurable con pg_restore, le calcula SHA256 y
    guarda una huella de conteos al lado del .dump para poder comparar
    despues de restaurar. Registra TODO en logs\ y termina con codigo de
    error si pg_dump falla.

    Seguridad:
      - El script NO contiene contrasenas.
      - Usa PGPASSWORD o un archivo .pgpass (PGPASSFILE / %APPDATA%\postgresql\pgpass.conf).
      - Corre pg_dump con -w (--no-password): si falta la credencial falla
        en vez de quedar colgado esperando un prompt.

.PARAMETER DbName
    Base a respaldar. Por defecto: foodstore.

.PARAMETER BackupDir
    Carpeta de salida de los .dump. Por defecto: <raiz del TP>\backups.

.PARAMETER LogDir
    Carpeta de logs. Por defecto: <raiz del TP>\logs.

.PARAMETER KeepDays
    Si es mayor a 0, borra respaldos mas viejos que N dias (0 = no borra).

.EXAMPLE
    $env:PGPASSWORD = '***'
    .\scripts\backup_foodstore.ps1

.EXAMPLE
    .\scripts\backup_foodstore.ps1 -DbName foodstore_u5 -KeepDays 14
#>
[CmdletBinding()]
param(
    [string] $DbName           = 'foodstore',
    [string] $DbHost           = 'localhost',
    [int]    $Port             = 5432,
    [string] $DbUser           = 'postgres',
    [string] $BackupDir        = '',
    [string] $LogDir           = '',
    [string] $RepoRoot         = '',
    [int]    $CompressionLevel = 6,
    [int]    $KeepDays         = 0
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------
# Rutas
# ---------------------------------------------------------------------
if (-not $RepoRoot)  { $RepoRoot  = Split-Path -Parent $PSScriptRoot }
if (-not $BackupDir) { $BackupDir = Join-Path $RepoRoot 'backups' }
if (-not $LogDir)    { $LogDir    = Join-Path $RepoRoot 'logs' }
$SqlDir = Join-Path $RepoRoot 'sql'

$timestamp  = Get-Date -Format 'yyyyMMdd_HHmmss'
$dumpPath   = Join-Path $BackupDir ('{0}_{1}.dump'         -f $DbName, $timestamp)
$hashPath   = Join-Path $BackupDir ('{0}_{1}.dump.sha256'  -f $DbName, $timestamp)
$countsPath = Join-Path $BackupDir ('{0}_{1}.conteos.txt'  -f $DbName, $timestamp)
$script:LogFile = Join-Path $LogDir ('backup_{0}.log' -f (Get-Date -Format 'yyyyMMdd'))

# ---------------------------------------------------------------------
# Utilidades
# ---------------------------------------------------------------------
function Write-Log {
    param([string] $Message)
    $line = '[{0}] {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
    Write-Host $line
    Add-Content -LiteralPath $script:LogFile -Value $line -Encoding UTF8
}

function Invoke-Native {
    # Ejecuta un comando externo y devuelve stdout+stderr como texto plano.
    # En PowerShell 5.1 el stderr de un .exe llega como ErrorRecord: se
    # convierte a string antes de formatear para no ensuciar el log con
    # metadatos de PowerShell.
    param([string] $Exe, [string[]] $Arguments)

    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $raw = (& $Exe @Arguments 2>&1)
        $code = $LASTEXITCODE
        $output = ($raw | ForEach-Object {
            if ($_ -is [System.Management.Automation.ErrorRecord]) { $_.Exception.Message }
            else { [string]$_ }
        }) -join [Environment]::NewLine
    }
    finally {
        $ErrorActionPreference = $previous
    }
    return [pscustomobject]@{ Output = $output.Trim(); ExitCode = $code }
}

function Format-Num {
    param([double] $Value, [int] $Decimals = 2)
    return $Value.ToString('F' + $Decimals, [System.Globalization.CultureInfo]::InvariantCulture)
}

function Assert-Tool {
    param([string] $Name)
    $cmd = Get-Command $Name -ErrorAction SilentlyContinue
    if (-not $cmd) {
        throw "No se encontro '$Name' en el PATH. Agregar C:\Program Files\PostgreSQL\<version>\bin o ajustar el PATH."
    }
    return $cmd.Source
}

function Assert-Credencial {
    $pgPassEnv = $env:PGPASSFILE
    $pgPassDef = Join-Path $env:APPDATA 'postgresql\pgpass.conf'
    if ([string]::IsNullOrEmpty($env:PGPASSWORD) -and
        [string]::IsNullOrEmpty($pgPassEnv) -and
        -not (Test-Path -LiteralPath $pgPassDef)) {
        throw @'
No hay credencial configurada para PostgreSQL.
El script no guarda contrasenas a proposito. Opciones:
  1) $env:PGPASSWORD = '<clave>'          (solo en la sesion de la terminal)
  2) Crear %APPDATA%\postgresql\pgpass.conf con:  localhost:5432:*:postgres:<clave>
  3) $env:PGPASSFILE = 'C:\ruta\mi.pgpass'
'@
    }
}

# ---------------------------------------------------------------------
# 0. Preparacion
# ---------------------------------------------------------------------
$inicio = Get-Date
New-Item -ItemType Directory -Force -Path $BackupDir | Out-Null
New-Item -ItemType Directory -Force -Path $LogDir    | Out-Null

Write-Log '==================== INICIO RESPALDO ===================='
Write-Log ("db={0} host={1} port={2} user={3} destino={4}" -f $DbName, $DbHost, $Port, $DbUser, $BackupDir)

try {
    $pgDump     = Assert-Tool 'pg_dump'
    $pgRestore  = Assert-Tool 'pg_restore'
    $psql       = Assert-Tool 'psql'
    Assert-Credencial

    $version = (Invoke-Native -Exe $pgDump -Arguments @('--version')).Output
    Write-Log ("cliente={0}" -f $version)

    # --- 0.1 Conectividad + tamano de la base -------------------------
    $connArgs = @('-h', $DbHost, '-p', "$Port", '-U', $DbUser, '-d', $DbName,
                  '-w', '-X', '-q', '-A', '-t', '-F', '|')
    $check = Invoke-Native -Exe $psql -Arguments ($connArgs + @(
        '-c', "SELECT current_database() || '|' || pg_size_pretty(pg_database_size(current_database()));"))
    if ($check.ExitCode -ne 0) {
        throw ("No se pudo conectar a {0}: {1}" -f $DbName, $check.Output)
    }
    Write-Log ("conexion=OK base_tamano={0}" -f $check.Output)

    # --- 0.2 Huella previa al respaldo (para comparar al restaurar) ----
    $metricasArgs = $connArgs + @('-f', (Join-Path $SqlDir 'metricas.sql'))
    $counts = Invoke-Native -Exe $psql -Arguments $metricasArgs
    if ($counts.ExitCode -ne 0) {
        throw ("Fallo la captura de conteos previos: {0}" -f $counts.Output)
    }
    $header = @(
        '# Huella previa al respaldo (mismas metricas se comparan al restaurar)',
        ('# base:   ' + $DbName),
        ('# fecha:  ' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss')),
        ('# archivo: ' + (Split-Path -Leaf $dumpPath))
    ) -join [Environment]::NewLine
    Set-Content -LiteralPath $countsPath -Value ($header + [Environment]::NewLine + $counts.Output + [Environment]::NewLine) -Encoding UTF8
    Write-Log ("conteos_previos={0}" -f $countsPath)
    foreach ($line in ($counts.Output -split "`r?`n")) { if ($line.Trim()) { Write-Log ("  huella " + $line.Trim()) } }

    # --- 0.3 Respaldo -------------------------------------------------
    $dumpArgs = @('-h', $DbHost, '-p', "$Port", '-U', $DbUser, '-d', $DbName,
                  '-Fc', '-Z', "$CompressionLevel", '-w', '--lock-wait-timeout=60s',
                  '-f', $dumpPath)
    Write-Log ("pg_dump -Fc -Z {0} -> {1}" -f $CompressionLevel, $dumpPath)

    $cronometro = [System.Diagnostics.Stopwatch]::StartNew()
    $dump       = Invoke-Native -Exe $pgDump -Arguments $dumpArgs
    $cronometro.Stop()
    $duracion   = Format-Num $cronometro.Elapsed.TotalSeconds

    if ($dump.Output) {
        Write-Log '--- salida de pg_dump ---'
        foreach ($line in ($dump.Output -split "`r?`n")) { if ($line.Trim()) { Write-Log ('  ' + $line.Trim()) } }
    }

    # --- 0.4 Verificacion del artefacto -------------------------------
    if ($dump.ExitCode -ne 0) {
        if (Test-Path -LiteralPath $dumpPath) { Remove-Item -LiteralPath $dumpPath -Force }
        throw ("pg_dump fallo con codigo {0}. Se descarta el archivo parcial." -f $dump.ExitCode)
    }
    if (-not (Test-Path -LiteralPath $dumpPath)) {
        throw 'pg_dump termino con codigo 0 pero no genero el archivo.'
    }
    $info = Get-Item -LiteralPath $dumpPath
    if ($info.Length -le 0) {
        Remove-Item -LiteralPath $dumpPath -Force
        throw 'El respaldo quedo vacio (0 bytes).'
    }

    # Integridad del archivo: SHA256 y lectura del indice (TOC).
    $hash = (Get-FileHash -LiteralPath $dumpPath -Algorithm SHA256).Hash
    Set-Content -LiteralPath $hashPath -Value $hash -Encoding ASCII

    $toc    = Invoke-Native -Exe $pgRestore -Arguments @('-l', $dumpPath)
    $tocQty = 0
    if ($toc.ExitCode -eq 0) {
        $tocQty = ($toc.Output -split "`r?`n" | Where-Object { $_.Trim() -and -not $_.TrimStart().StartsWith(';') }).Count
    }
    if ($toc.ExitCode -ne 0 -or $tocQty -lt 1) {
        throw ("El respaldo no es legible por pg_restore (codigo {0}, entradas TOC {1})." -f $toc.ExitCode, $tocQty)
    }

    Write-Log ("dump=OK bytes={0} duracion_s={1} toc_entradas={2}" -f $info.Length, $duracion, $tocQty)
    Write-Log ("sha256={0}" -f $hash)
    Write-Log ("archivo={0}" -f $info.FullName)
    Write-Log ("huella={0}" -f $countsPath)

    # --- 0.5 Politica de retencion (opcional) -------------------------
    if ($KeepDays -gt 0) {
        $limite = (Get-Date).AddDays(-$KeepDays)
        $viejos = Get-ChildItem -LiteralPath $BackupDir -File |
                  Where-Object { $_.LastWriteTime -lt $limite -and
                                 ($_.Name -like "$DbName`_*.dump" -or
                                  $_.Name -like "$DbName`_*.dump.sha256" -or
                                  $_.Name -like "$DbName`_*.conteos.txt") }
        foreach ($f in $viejos) {
            Remove-Item -LiteralPath $f.FullName -Force
            Write-Log ("retencion=borrado {0}" -f $f.Name)
        }
    }

    $total = Format-Num ((Get-Date) - $inicio).TotalSeconds
    Write-Log ("estado=OK duracion_total_s={0}" -f $total)
    Write-Log '===================== FIN RESPALDO ======================'
    Write-Host ("BACKUP_OK;db={0};file={1};bytes={2};sha256={3};duration_s={4};toc_entries={5}" -f `
                $DbName, $info.FullName, $info.Length, $hash, $duracion, $tocQty)
    exit 0
}
catch {
    Write-Log ("estado=FALLO motivo={0}" -f $_.Exception.Message)
    # No dejar artefactos huerfanos: si el respaldo fallo, el .dump, su
    # hash y la huella de conteos no sirven y confundirian a un restore
    # posterior (que busca el .dump mas reciente de la carpeta).
    foreach ($parcial in @($dumpPath, $hashPath, $countsPath)) {
        if (Test-Path -LiteralPath $parcial) {
            Remove-Item -LiteralPath $parcial -Force -ErrorAction SilentlyContinue
            Write-Log ("limpieza=borrado {0}" -f (Split-Path -Leaf $parcial))
        }
    }
    Write-Log '===================== FIN RESPALDO ======================'
    Write-Host ("BACKUP_FAIL;db={0};motivo={1}" -f $DbName, $_.Exception.Message)
    exit 1
}
