# =====================================================================
# U6 · Registro de la tarea programada de respaldo (Windows)
# Food Store — Escudero / Naranjo
#
# Requiere que la cuenta que ejecuta la tarea tenga configurado
# %APPDATA%\postgresql\pgpass.conf. El script de respaldo corre con -w
# (--no-password): si falta la credencial, falla con código 1 en vez de
# quedar colgado esperando un prompt.
#
# Uso:
#   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\programar_backup.ps1
#   powershell ... -File .\scripts\programar_backup.ps1 -Time 00:30 -TaskName "FoodStore-Backup"
#
# Verificación:
#   schtasks /Query /TN "FoodStore-Backup" /V /FO LIST
# =====================================================================
[CmdletBinding()]
param(
    [string] $TaskName = 'FoodStore-Backup',
    [string] $Time     = '00:30',
    [string] $RepoRoot = ''
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if (-not $RepoRoot) { $RepoRoot = Split-Path -Parent $PSScriptRoot }
$backupScript = Join-Path $RepoRoot 'scripts\backup_foodstore.ps1'

if (-not (Test-Path -LiteralPath $backupScript)) {
    throw "No se encontró $backupScript"
}

if ($Time -notmatch '^\d{2}:\d{2}$') {
    throw "Hora inválida: '$Time'. Formato esperado HH:mm (24 h)."
}

$action = 'powershell -NoProfile -ExecutionPolicy Bypass -File "{0}"' -f $backupScript
$args = @('/Create', '/SC', 'DAILY', '/ST', $Time, '/TN', $TaskName, '/TR', $action, '/F')

Write-Host "Registrando tarea '$TaskName' a las $Time..."
Write-Host ("schtasks " + ($args -join ' '))
$output = & schtasks @args 2>&1
$code = $LASTEXITCODE
$output | ForEach-Object { Write-Host $_ }

if ($code -ne 0) {
    throw "schtasks devolvió código $code. La tarea no quedó registrada."
}

Write-Host ''
Write-Host 'Tarea registrada. Verificación:'
& schtasks /Query /TN $TaskName /V /FO LIST 2>&1 | Select-Object -First 20
