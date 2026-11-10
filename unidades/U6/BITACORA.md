# BITÁCORA — uso de OpenCode en el TP U6

Registro de qué se pidió a la herramienta, qué devolvió, **qué se corrigió en revisión** y con qué
comando se verificó. El TP evalúa la corrección del procedimiento, no el volumen de texto generado:
por eso cada script de este repo fue ejecutado contra la base real antes de darlo por bueno.

## 1. Insumos entregados a la herramienta

- `SPEC_U6.md` (este repo): tareas, frecuencia, criterio de terminación, RPO/RTO objetivo y reglas de seguridad.
- `AGENTS.md` del repo `FoodStore-BD` (orden de ejecución, borrado lógico, total desnormalizado con triggers, convenciones de nombres). La copia incluida en este repo es una versión reescrita a partir del esquema real del respaldo del 29/10, para que coincida con la base.
- Esquema real: `schema.sql`, `data.sql`, `objects.sql` (5 tablas, 4 vistas, 6 funciones, 5 triggers, `sp_crear_pedido`).
- Restricción explícita: PostgreSQL 18.6 local, Windows, PowerShell 5.1, sin contraseñas en archivos.

## 2. Qué se generó como primera versión

`health_check.sql`, `maintenance.sql`, `metricas.sql`, `validacion_restore.sql`,
`backup_foodstore.ps1` y `restore_test.ps1`, más el esqueleto del informe.

## 3. Decisiones que tomó el equipo (no la herramienta)

| Decisión | Motivo |
|---|---|
| Rechazar `VACUUM FULL` en el plan | Lock `ACCESS EXCLUSIVE` + reescritura completa: inaceptable en una base operativa. Se reemplazó por diagnóstico previo y `VACUUM` simple / `ANALYZE` condicional. |
| Medir la restauración con una huella de métricas | Comparar conteos "a ojo" no es verificable ni repetible. `metricas.sql` se corre antes y después y el script falla si difiere una sola métrica. |
| Guardas de seguridad en el simulacro | El script se niega a escribir sobre `foodstore`, `postgres`, `template*` y exige `test`/`restore` en el nombre del destino. |
| SHA256 del `.dump` | Un respaldo sin verificación de integridad no es un respaldo: el hash se guarda al generarlo y se revalida antes de restaurar. |
| `-w` en `pg_dump` | En una tarea programada un prompt de contraseña cuelga el proceso. Mejor fallar con código de error. |

## 4. Defectos encontrados al probar y cómo se corrigieron

| # | Síntoma observado al ejecutar | Corrección aplicada |
|---|---|---|
| 1 | `ERROR: function pg_size_pretty(interval) does not exist` en `health_check.sql` | Se dejó el intervalo crudo (`max(now() - state_change)`) en lugar de formatearlo como tamaño. |
| 2 | `\pset pager off` escribía "El paginador no se usará." dentro de la evidencia | Se quitó del `.sql`; el paginador se apaga en la invocación (`-P pager=off`). |
| 3 | `psql -o archivo` no capturaba los `\echo` de cabecera: la evidencia quedaba sin títulos de sección | El script ahora captura la salida completa (stdout + stderr) y la escribe como texto. |
| 4 | PowerShell 5.1 convertía el stderr de `pg_dump` en `ErrorRecord` y el log quedaba con `CategoryInfo`/`FullyQualifiedErrorId` | `Invoke-Native` mapea cada `ErrorRecord` a `$_.Exception.Message` antes de formatear. |
| 5 | Duraciones como `0,42` (coma decimal) rompían la lectura de los marcadores | Formateo con `CultureInfo.InvariantCulture`. |
| 6 | Un `CASE` del semáforo tenía una rama inalcanzable (el primer `WHEN` ya cubría el caso) | Se reordenaron las condiciones: primero "sin estadísticas **y** `n_live_tup = 0`". |
| 7 | `maintenance.sql` ejecutaba los `ANALYZE` pero la evidencia solo mostraba `ANALYZE` sin la tabla | Se agregó un paso que imprime la sentencia planificada antes de `\gexec`. |
| 8 | El control de conexiones mostraba `espera_maxima = -00:00:00.000001` (resolución del reloj del sistema) | Se acota el intervalo con `GREATEST(..., interval '0')`. |
| 9 | Cuando `pg_dump` fallaba a mitad de ejecución quedaba el `.conteos.txt` huérfano al lado del respaldo | El `catch` borra los tres artefactos (`.dump`, `.sha256`, `.conteos.txt`): un restore posterior no puede tomar una huella sin respaldo. |
| 10 | El umbral de bloat (`> 50` tuplas muertas **y** `> 10 %`) daba `OK` con `pedido` al **64,71 %** (11 de 17): el umbral absoluto de 50 nunca se alcanza en tablas chicas | Regla nueva: **≥ 10** tuplas muertas **y > 20 %** sobre `n_live_tup + n_dead_tup`, en `health_check.sql` y `maintenance.sql`. El resumen de salud ahora incluye `tablas_bloat`, así el semáforo no ignora el caso. |
| 11 | `restore_test.ps1` aceptaba `-Force` para saltar la guarda de "nombre descartable" y pasaba el nombre sin validar a `createdb`/`DROP` | Se eliminó `-Force`; se exige `^[A-Za-z][A-Za-z0-9_]{0,62}$` antes de tocar nada. |
| 12 | `pg_restore` corría sin `--exit-on-error`: una restauración parcial podía terminar con código 0 y el script seguía a las validaciones | Se agregó `--exit-on-error`; si algo falla, el `catch` dropea la base parcial para no dejar un destino a medias. |
| 13 | `-SkipCompare` no omitía nada: la comparación se ejecutaba igual y podía hacer fallar el simulacro | La comparación queda dentro del `else`; con `-SkipCompare` se registra `comparacion=OMITIDA` y el resumen usa las métricas restauradas. |
| 14 | Las evidencias de consola de `backup`/`restore` quedaron vacías (5 bytes): `Write-Host` no pasa por el pipeline que se redirigía a archivo | La captura de la re-ejecución redirige también el *information stream* (`6>&1`); los archivos ahora tienen la salida completa (30 y 34 líneas). |

Ninguno de estos defectos se detectó leyendo el código: aparecieron al ejecutar los scripts contra
`foodstore` y `foodstore_restore_test`.

## 5. Verificación ejecutada (comandos y resultado)

```powershell
$env:PGPASSWORD = '<clave>'   # solo en la sesión; nunca en archivos

# Salud antes de mantener -> detecta el problema real
psql -d foodstore -P pager=off -f sql\health_check.sql
#   pedido: 11 tuplas muertas (64,71 %) | tablas_bloat = 1 | estado_general = ATENCION

# Mantenimiento condicional -> actúa y luego es idempotente
psql -d foodstore -P pager=off -f sql\maintenance.sql
#   1.a corrida: 1 VACUUM (VERBOSE, ANALYZE) sobre pedido, 11 -> 0 tuplas muertas
#   2.a corrida: ninguna sentencia planificada (nada pendiente)

# Respaldo
.\scripts\backup_foodstore.ps1
#   BACKUP_OK bytes=26584 toc_entries=56 sha256=80A22528...

# Simulacro
.\scripts\restore_test.ps1
#   pg_restore exit=0 avisos=0 | 17/17 métricas OK | RTO=1.56 s | RPO=0.19 min

# Salud sobre la base restaurada (las estadísticas no viajan en el dump)
psql -d foodstore_restore_test -v db_name=foodstore_restore_test -f sql\health_check.sql
#   tablas_sin_estadisticas = 5 | tablas_bloat = 0

# Rutas de fallo
.\scripts\backup_foodstore.ps1 -DbName foodstore_inexistente   # exit 1, BACKUP_FAIL
.\scripts\backup_foodstore.ps1 -CompressionLevel 99           # exit 1, pg_dump falla, sin .dump ni .conteos
.\scripts\restore_test.ps1 -TargetDb foodstore                # exit 1, negativa de seguridad
```

## 6. Qué quedó verificado por una persona

- Lectura completa de los scripts antes de ejecutarlos.
- Confirmación de que `foodstore` quedó intacta después del simulacro (el mismo conteo de filas antes y después).
- Revisión de que ningún archivo del repo contiene la contraseña (`Select-String` sobre el árbol).
- Lectura del informe contra las salidas crudas: cada número del informe sale de un archivo de `docs/evidencias/`.

## 7. Limitaciones conocidas

- El script de respaldo es PowerShell (el TP acepta `.ps1` **o** `.sh`). No se incluye versión bash
  para no entregar código sin probar en este entorno.
- `archive_mode = off`: el respaldo es un dump lógico, no hay PITR. Es la mejora propuesta en el informe.
- El RTO observado (1,56 s) corresponde a una base de 8,6 MB y 40 filas: no es extrapolable a producción.
