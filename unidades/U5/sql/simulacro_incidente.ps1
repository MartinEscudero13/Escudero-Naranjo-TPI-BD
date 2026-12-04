# =====================================================================
# TP U5 Parte C — wrapper reproducible (PowerShell)
# Ejecuta TODO el simulacro como app_web, no como postgres:
#   1-3) logins fallidos, login exitoso y lectura masiva
#   4)   intento de GRANT admin_datos TO app_web (debe fallar)
#
# Antes de correrlo, activar el logging de la Parte C (como postgres):
#   ALTER SYSTEM SET log_connections='on';
#   ALTER SYSTEM SET log_disconnections='on';
#   ALTER SYSTEM SET log_statement='all';
#   SELECT pg_reload_conf();
# Despues, volver a log_statement='default' y recargar.
# =====================================================================
$ErrorActionPreference = 'Continue'
$env:PGPASSWORD = $env:TPI_WEB_PASSWORD
if (-not $env:PGPASSWORD) {
    throw 'Definí TPI_WEB_PASSWORD con la clave del rol app_web antes de ejecutar.'
}
$env:PGAPPNAME  = 'U5_AUDIT_C'
$db = 'foodstore_u5'
$here = $PSScriptRoot

Write-Host 'Paso 1-3: como app_web'
psql -h localhost -U app_web -d $db -v ON_ERROR_STOP=1 -f (Join-Path $here 'simulacro_incidente.sql')
if ($LASTEXITCODE -ne 0) {
    Write-Error 'Fallo inesperado en los pasos 1-3 (deberian funcionar como app_web).'
    exit 1
}

Write-Host 'Paso 4: intento de escalamiento como app_web (debe fallar)'
psql -h localhost -U app_web -d $db -v ON_ERROR_STOP=1 -f (Join-Path $here 'simulacro_escalamiento.sql')
$blocked = ($LASTEXITCODE -ne 0)

if ($blocked) {
    Write-Host 'ESCALAMIENTO_BLOQUEADO:True'
    exit 0
} else {
    Write-Error 'El escalamiento NO fue bloqueado: revisar membresias/permisos.'
    exit 1
}
