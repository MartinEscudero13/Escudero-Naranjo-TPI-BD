<#
.SYNOPSIS
    Simulacro de restauracion contra reloj (RTO) sobre una base descartable.

.DESCRIPTION
    Toma el ultimo respaldo custom (o el indicado), lo restaura en
    `foodstore_restore_test`, corre las validaciones minimas del TP y mide:

      - RTO observado: segundos desde ANTES de crear la base hasta que
        las validaciones terminan bien.
      - RPO observado: antiguedad del respaldo al momento del simulacro.

    Compara la huella de conteos guardada junto al .dump contra la base
    restaurada (tabla por tabla y objetos del esquema). Si algo no coincide,
    termina con codigo 1 aunque el cronometro haya corrido.

    Seguridad:
      - Se niega a escribir sobre `foodstore`, `postgres` o `template*`.
      - El nombre destino debe contener `test` o `restore`.
      - Solo dropea/crea la base destino: la base principal no se toca.

.PARAMETER BackupFile
    Ruta del .dump a restaurar. Si se omite, usa el mas reciente de backups\.

.PARAMETER TargetDb
    Base descartable de destino. Por defecto: foodstore_restore_test.

.PARAMETER KeepTarget
    Si se indica, no se dropea la base destino al terminar (queda para
    inspeccion manual). Por defecto, ante un fallo el script borra la base
    parcialmente restaurada; con este switch esa limpieza automatica se omite.

.EXAMPLE
    $env:PGPASSWORD = '***'
    .\scripts\restore_test.ps1

.EXAMPLE
    .\scripts\restore_test.ps1 -BackupFile .\backups\foodstore_20261028_101500.dump
#>
[CmdletBinding()]
param(
    [string] $BackupFile = '',
    [string] $TargetDb   = 'foodstore_restore_test',
    [string] $DbHost     = 'localhost',
    [int]    $Port       = 5432,
    [string] $DbUser     = 'postgres',
    [string] $BackupDir  = '',
    [string] $LogDir     = '',
    [string] $DocsDir    = '',
    [string] $RepoRoot   = '',
    [switch] $KeepTarget,
    [switch] $SkipCompare
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------
# Rutas
# ---------------------------------------------------------------------
if (-not $RepoRoot)  { $RepoRoot  = Split-Path -Parent $PSScriptRoot }
if (-not $BackupDir) { $BackupDir = Join-Path $RepoRoot 'backups' }
if (-not $LogDir)    { $LogDir    = Join-Path $RepoRoot 'logs' }
if (-not $DocsDir)   { $DocsDir   = Join-Path $RepoRoot 'docs\evidencias' }
$SqlDir = Join-Path $RepoRoot 'sql'

$timestamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$script:LogFile = Join-Path $LogDir ('restore_{0}.log' -f (Get-Date -Format 'yyyyMMdd'))

function Write-Log {
    param([string] $Message)
    $line = '[{0}] {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
    Write-Host $line
    Add-Content -LiteralPath $script:LogFile -Value $line -Encoding UTF8
}

function Invoke-Native {
    # Ejecuta un comando externo y devuelve stdout+stderr como texto plano
    # (en PowerShell 5.1 el stderr llega como ErrorRecord y se convierte
    # antes de formatear, para no ensuciar la evidencia).
    param([string] $Exe, [string[]] $Arguments)
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $raw  = (& $Exe @Arguments 2>&1)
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
    if (-not $cmd) { throw "No se encontro '$Name' en el PATH." }
    return $cmd.Source
}

function Read-Metricas {
    param([string] $Path)
    $map = @{}
    if (-not (Test-Path -LiteralPath $Path)) { return $map }
    foreach ($raw in (Get-Content -LiteralPath $Path)) {
        $line = $raw.Trim().TrimStart([char]0xFEFF)
        if (-not $line -or $line.StartsWith('#')) { continue }
        $parts = $line.Split('|')
        if ($parts.Count -ne 2) { continue }
        $clave = $parts[0].Trim()
        $valor = 0L
        if ([int64]::TryParse($parts[1].Trim(), [ref] $valor)) { $map[$clave] = $valor }
    }
    return $map
}

New-Item -ItemType Directory -Force -Path $LogDir  | Out-Null
New-Item -ItemType Directory -Force -Path $DocsDir | Out-Null

Write-Log '================ INICIO SIMULACRO DE RESTAURACION ================'

$cronometro = $null
$psql = $null
$TargetCreated = $false
try {
    # ---------------------------------------------------------------
    # 0. Guardas de seguridad (antes de tocar nada)
    # ---------------------------------------------------------------
    $prohibidas = @('foodstore', 'postgres', 'template0', 'template1')
    if ($prohibidas -contains $TargetDb.ToLowerInvariant()) {
        throw ("Negativa de seguridad: '{0}' es una base protegida. El simulacro solo escribe en una base descartable." -f $TargetDb)
    }
    if ($TargetDb -notmatch '(?i)(test|restore)') {
        throw ("Negativa de seguridad: '{0}' no parece descartable (no contiene 'test' ni 'restore')." -f $TargetDb)
    }
    if ($TargetDb -notmatch '^[A-Za-z][A-Za-z0-9_]{0,62}$') {
        throw ("Nombre de base invalido: '{0}'. Solo letras, numeros y guion bajo (max. 63)." -f $TargetDb)
    }

    $psql      = Assert-Tool 'psql'
    $createdb  = Assert-Tool 'createdb'
    $pgRestore = Assert-Tool 'pg_restore'

    if ([string]::IsNullOrEmpty($env:PGPASSWORD) -and
        [string]::IsNullOrEmpty($env:PGPASSFILE) -and
        -not (Test-Path -LiteralPath (Join-Path $env:APPDATA 'postgresql\pgpass.conf'))) {
        throw 'No hay credencial configurada (PGPASSWORD / PGPASSFILE / pgpass.conf).'
    }

    # ---------------------------------------------------------------
    # 1. Elegir respaldo
    # ---------------------------------------------------------------
    if (-not $BackupFile) {
        $ultimo = Get-ChildItem -LiteralPath $BackupDir -Filter '*.dump' -File -ErrorAction SilentlyContinue |
                  Sort-Object LastWriteTime -Descending | Select-Object -First 1
        if (-not $ultimo) { throw ("No hay respaldos en {0}. Ejecutar antes scripts\backup_foodstore.ps1" -f $BackupDir) }
        $BackupFile = $ultimo.FullName
    }
    if (-not (Test-Path -LiteralPath $BackupFile)) { throw ("No existe el respaldo indicado: {0}" -f $BackupFile) }

    $dump   = Get-Item -LiteralPath $BackupFile
    $counts = $BackupFile -replace '\.dump$', '.conteos.txt'
    $hash   = $BackupFile -replace '\.dump$', '.dump.sha256'
    Write-Log ("respaldo={0}" -f $dump.FullName)
    Write-Log ("respaldo_bytes={0} creado={1:yyyy-MM-dd HH:mm:ss}" -f $dump.Length, $dump.LastWriteTime)

    # Integridad: el hash tiene que coincidir con el calculado al respaldar.
    if (Test-Path -LiteralPath $hash) {
        $esperado = (Get-Content -LiteralPath $hash -Raw).Trim()
        $actual   = (Get-FileHash -LiteralPath $BackupFile -Algorithm SHA256).Hash
        if ($esperado -ne $actual) {
            throw 'El SHA256 del respaldo no coincide con el registrado: archivo alterado o corrupto.'
        }
        Write-Log ("sha256=OK ({0})" -f $actual)
    }
    else {
        Write-Log 'sha256=ADVERTENCIA: no hay archivo .sha256 para comparar.'
    }

    if (-not (Test-Path -LiteralPath $counts) -and -not $SkipCompare) {
        throw ("Falta la huella de conteos ({0}). No se puede comparar pre/post sin ella." -f $counts)
    }

    # ---------------------------------------------------------------
    # 2. Preparar destino descartable (fuera del cronometro)
    # ---------------------------------------------------------------
    $connAdmin = @('-h', $DbHost, '-p', "$Port", '-U', $DbUser, '-d', 'postgres', '-w', '-X', '-q')
    $drop = Invoke-Native -Exe $psql -Arguments ($connAdmin + @(
        '-c', ("DROP DATABASE IF EXISTS ""{0}"" WITH (FORCE);" -f $TargetDb)))
    if ($drop.ExitCode -ne 0) { throw ("No se pudo limpiar la base destino: {0}" -f $drop.Output) }
    Write-Log ("destino_limpio={0}" -f $TargetDb)

    # ---------------------------------------------------------------
    # 3. Cronometro: arranca INMEDIATAMENTE antes de crear la base
    # ---------------------------------------------------------------
    $cronometro = [System.Diagnostics.Stopwatch]::StartNew()
    $inicio     = Get-Date
    $rpoMin     = ($inicio - $dump.LastWriteTime).TotalMinutes
    Write-Log ("cronometro=INICIO {0:yyyy-MM-dd HH:mm:ss.fff} rpo_observado_min={1}" -f $inicio, (Format-Num $rpoMin))

    $create = Invoke-Native -Exe $createdb -Arguments @(
        '-h', $DbHost, '-p', "$Port", '-U', $DbUser, '-w', $TargetDb)
    if ($create.ExitCode -ne 0) { throw ("createdb fallo: {0}" -f $create.Output) }
    $TargetCreated = $true
    Write-Log ("createdb=OK base={0}" -f $TargetDb)

    # ---------------------------------------------------------------
    # 4. Restauracion
    # ---------------------------------------------------------------
    $restoreArgs = @('-h', $DbHost, '-p', "$Port", '-U', $DbUser, '-d', $TargetDb,
                     '-w', '--no-owner', '--no-privileges', '--exit-on-error', $BackupFile)
    $restore = Invoke-Native -Exe $pgRestore -Arguments $restoreArgs
    $evidenceRestore = Join-Path $DocsDir ('restore_{0}_pg_restore.txt' -f $timestamp)
    Set-Content -LiteralPath $evidenceRestore -Value $restore.Output -Encoding UTF8

    $avisos = @($restore.Output -split "`r?`n" | Where-Object { $_ -match '(?i)warning|error' })
    Write-Log ("pg_restore exit={0} avisos={1} log={2}" -f $restore.ExitCode, $avisos.Count, $evidenceRestore)
    if ($restore.ExitCode -ne 0) { throw ("pg_restore fallo con codigo {0}: {1}" -f $restore.ExitCode, $restore.Output) }

    # ---------------------------------------------------------------
    # 5. Validaciones minimas (el cronometro sigue corriendo)
    # ---------------------------------------------------------------
    $connTarget = @('-h', $DbHost, '-p', "$Port", '-U', $DbUser, '-d', $TargetDb, '-w', '-X', '-q')

    $evidenceValidacion = Join-Path $DocsDir ('restore_{0}_validacion.txt' -f $timestamp)
    $val = Invoke-Native -Exe $psql -Arguments ($connTarget + @(
        '-P', 'pager=off', '-f', (Join-Path $SqlDir 'validacion_restore.sql')))
    if ($val.ExitCode -ne 0) { throw ("Las validaciones fallaron: {0}" -f $val.Output) }
    Set-Content -LiteralPath $evidenceValidacion -Value $val.Output -Encoding UTF8

    $post = Invoke-Native -Exe $psql -Arguments ($connTarget + @(
        '-A', '-t', '-F', '|', '-f', (Join-Path $SqlDir 'metricas.sql')))
    if ($post.ExitCode -ne 0) { throw ("No se pudieron leer las metricas post-restauracion: {0}" -f $post.Output) }

    $cronometro.Stop()
    $rtoSec = $cronometro.Elapsed.TotalSeconds
    Write-Log ("cronometro=FIN rto_observado_s={0}" -f (Format-Num $rtoSec))

    $evidenceMetricas = Join-Path $DocsDir ('restore_{0}_metricas.txt' -f $timestamp)
    Set-Content -LiteralPath $evidenceMetricas -Value $post.Output -Encoding UTF8

    # ---------------------------------------------------------------
    # 6. Comparacion contra la huella pre-respaldo
    # ---------------------------------------------------------------
    $despues = @{}
    foreach ($raw in ($post.Output -split "`r?`n")) {
        $line = $raw.Trim()
        if (-not $line) { continue }
        $parts = $line.Split('|')
        if ($parts.Count -ne 2) { continue }
        $v = 0L
        if ([int64]::TryParse($parts[1].Trim(), [ref] $v)) { $despues[$parts[0].Trim()] = $v }
    }

    $comparacion = 'OK'
    if ($SkipCompare) {
        $comparacion = 'OMITIDA'
        Write-Log 'comparacion=OMITIDA (-SkipCompare)'
    }
    else {
        $antes = Read-Metricas -Path $counts
        $diferencias = New-Object System.Collections.Generic.List[string]
        foreach ($clave in ($antes.Keys | Sort-Object)) {
            if (-not $despues.ContainsKey($clave)) {
                $diferencias.Add(("{0}: no existe en la base restaurada" -f $clave))
                continue
            }
            if ($antes[$clave] -ne $despues[$clave]) {
                $diferencias.Add(("{0}: antes={1} despues={2}" -f $clave, $antes[$clave], $despues[$clave]))
            }
            else {
                Write-Log ("  metric={0} valor={1} OK" -f $clave, $despues[$clave])
            }
        }

        foreach ($k in @('productos_invalidos', 'detalles_invalidos', 'pedidos_descuadrados')) {
            if ($despues.ContainsKey($k) -and $despues[$k] -ne 0) {
                $diferencias.Add(("{0} = {1} (deberia ser 0)" -f $k, $despues[$k]))
            }
        }

        if ($diferencias.Count -gt 0) {
            foreach ($d in $diferencias) { Write-Log ("DIFERENCIA {0}" -f $d) }
            Write-Log ("estado=FALLO rto_s={0} rpo_min={1}" -f (Format-Num $rtoSec), (Format-Num $rpoMin))
            Write-Log '================= FIN SIMULACRO DE RESTAURACION ================='
            Write-Host ("RESTORE_FAIL;rto_s={0};rpo_min={1};diferencias={2}" -f (Format-Num $rtoSec), (Format-Num $rpoMin), $diferencias.Count)
            exit 1
        }
    }

    # ---------------------------------------------------------------
    # 7. Resumen
    # ---------------------------------------------------------------
    $cantTablas = ($despues.Keys | Where-Object { $_ -in @('categoria','cliente_usuario','producto','pedido','detalle_pedido') }).Count
    $filas = 0L
    foreach ($k in @('categoria','cliente_usuario','producto','pedido','detalle_pedido')) {
        if ($despues.ContainsKey($k)) { $filas += $despues[$k] }
    }

    Write-Log ("validacion=OK comparacion={0} tablas_comparadas={1} filas_totales={2}" -f $comparacion, $cantTablas, $filas)
    Write-Log ("rto_s={0} rto_min={1} rpo_min={2} rpo_h={3}" -f `
               (Format-Num $rtoSec), (Format-Num ($rtoSec / 60)), (Format-Num $rpoMin), (Format-Num ($rpoMin / 60)))
    Write-Log ("evidencia_validacion={0}" -f $evidenceValidacion)
    Write-Log ("evidencia_metricas={0}" -f $evidenceMetricas)
    Write-Log ("base_destino={0} (queda disponible para inspeccion)" -f $TargetDb)
    Write-Log 'estado=OK'
    Write-Log '================= FIN SIMULACRO DE RESTAURACION ================='

    Write-Host ("RESTORE_OK;target={0};backup={1};rto_s={2};rpo_min={3};filas={4};comparacion={5};validacion={6}" -f `
                $TargetDb, $dump.Name, (Format-Num $rtoSec), (Format-Num $rpoMin), $filas, $comparacion, $evidenceValidacion)
    exit 0
}
catch {
    if ($cronometro -and $cronometro.IsRunning) { $cronometro.Stop() }
    $transcurrido = if ($cronometro) { Format-Num $cronometro.Elapsed.TotalSeconds } else { '0.00' }
    # Regla 6: no dejar una base parcialmente restaurada si el simulacro fallo
    #          (a menos que el usuario haya pedido conservarla con -KeepTarget).
    if ($TargetCreated -and $psql -and (-not $KeepTarget)) {
        $cleanup = Invoke-Native -Exe $psql -Arguments @(
            '-h', $DbHost, '-p', "$Port", '-U', $DbUser, '-d', 'postgres',
            '-w', '-X', '-q', '-c', ("DROP DATABASE IF EXISTS ""{0}"" WITH (FORCE);" -f $TargetDb))
        if ($cleanup.ExitCode -eq 0) {
            Write-Log ("limpieza=borrado base parcial {0}" -f $TargetDb)
        }
        else {
            Write-Log ("limpieza=FALLO al borrar {0}: {1}" -f $TargetDb, $cleanup.Output)
        }
    }
    Write-Log ("estado=FALLO motivo={0} tiempo_transcurrido_s={1}" -f $_.Exception.Message, $transcurrido)
    Write-Log '================= FIN SIMULACRO DE RESTAURACION ================='
    Write-Host ("RESTORE_FAIL;motivo={0}" -f $_.Exception.Message)
    exit 1
}
