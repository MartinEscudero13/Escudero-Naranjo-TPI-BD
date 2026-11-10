# TP U6 — Mantenimiento, respaldo y recuperación (Food Store)

Trabajo práctico de **Bases de Datos II — Unidad 6 (Semana 10)**. Martin Escudero y Lautaro Naranjo.

Este repo **no redefine** el esquema de Food Store: se apoya en la base ya construida por el repo
`FoodStore-BD` (`schema.sql` → `data.sql` → `objects.sql`) y agrega el ciclo de continuidad:
respaldo, monitoreo, mantenimiento y **simulacro de restauración medido**.

> **Resultado del simulacro real** (2026-10-29 12:10): **RTO = 1,56 s**, **RPO = 0,19 min**,
> `pg_restore` sin avisos, **17/17 métricas** iguales al pre-respaldo, inválidos = 0.

## Requisitos

- PostgreSQL 16 o superior con `psql`, `pg_dump`, `pg_restore` y `createdb` en el `PATH`
  (probado con PostgreSQL 18.6 en Windows).
- PowerShell 5.1 o superior.
- La base `foodstore` ya cargada (la crea `unidades/U1/sql`; este TP no la redefine).
- Credencial **fuera de los scripts**: `PGPASSWORD` en la sesión o `%APPDATA%\postgresql\pgpass.conf`.

```powershell
$env:PGPASSWORD = '<clave-del-usuario-postgres>'
```

## Uso (3 pasos)

```powershell
# 1. Respaldo (formato custom + SHA256 + huella de conteos)
.\scripts\backup_foodstore.ps1

# 2. (semanal) Revisión de mantenimiento y ANALYZE condicional
psql -h localhost -U postgres -d foodstore -P pager=off -f .\sql\maintenance.sql

# 3. Simulacro: restaura el último respaldo en foodstore_restore_test y mide RTO/RPO
.\scripts\restore_test.ps1
```

Chequeo de salud (diario, solo lectura):

```powershell
psql -h localhost -U postgres -d foodstore -P pager=off -f .\sql\health_check.sql
```

Salida esperada del simulacro:

```
RESTORE_OK;target=foodstore_restore_test;backup=foodstore_20261029_121019.dump;rto_s=1.56;rpo_min=0.19;...
```

## Estructura

| Archivo | Para qué |
|---|---|
| `SPEC_U6.md` | Especificación de una página: tareas, frecuencia, criterio de terminación, RPO/RTO objetivo y reglas de seguridad. |
| `sql/health_check.sql` | 5 controles: tamaño, conexiones, estado de tablas/estadísticas, consultas activas/bloqueos y configuración de respaldo. Termina con un semáforo `OK / ATENCION / CRITICO`. |
| `sql/maintenance.sql` | Revisión de autovacuum + diagnóstico + **acción condicional** (`ANALYZE`/`VACUUM` simple) + verificación posterior. Idempotente. |
| `sql/metricas.sql` | Huella de la base en formato `clave\|valor`: conteos, restricciones lógicas, consistencia de `pedido.total` e inventario de objetos. Se usa antes y después de restaurar. |
| `sql/validacion_restore.sql` | Validaciones mínimas del TP sobre la base restaurada + prueba funcional de `sp_crear_pedido` (con `ROLLBACK`). Se niega a correr sobre `foodstore`. |
| `scripts/backup_foodstore.ps1` | Respaldo `-Fc` con fecha/hora en el nombre, log, SHA256, verificación del TOC y borrado de artefactos parciales si falla. |
| `scripts/restore_test.ps1` | Simulacro contra reloj: `createdb` + `pg_restore --no-owner --no-privileges` + validaciones + comparación 1 a 1 + RTO/RPO. |
| `scripts/programar_backup.ps1` | Registra la tarea programada del respaldo diario con `schtasks`. |
| `docs/informe_u6.md` / `.pdf` | Informe post-incidente de una página, con diseño propio (`informe_u6.css`). |
| `docs/informe_u6.css` | Hoja de estilo del PDF: banner, métricas, tablas y tipografía. |
| `docs/build_pdf_u6.ps1` | Regenera `informe_u6.pdf` desde el markdown con Pandoc + Chrome/Edge. |
| `docs/evidencias/` | Salidas reales de cada ejecución (ver índice abajo). |
| `BITACORA.md` | Qué generó OpenCode, qué se revisó, qué se corrigió y cómo se verificó. |

## Decisiones técnicas

**Formato custom (`-Fc`) y no SQL plano.** Permite `pg_restore` selectivo, compresión y
verificación del índice (TOC) sin restaurar. El script exige que `pg_restore -l` liste al menos
una entrada: un `.dump` que existe pero no se puede leer no cuenta como respaldo.

**Huella de métricas junto al `.dump`.** El respaldo guarda un `*.conteos.txt` con 17 métricas
enteras (conteos por tabla, inválidos, descuadres, objetos del esquema). Al restaurar no se
comparan números "a ojo": el script falla si **una sola** métrica difiere. Además valida que
`pedido.total` (columna desnormalizada por triggers) siga cuadrando con la suma de sus detalles.

**`VACUUM FULL` prohibido.** Toma `ACCESS EXCLUSIVE`, reescribe la tabla completa y necesita
espacio libre equivalente. `maintenance.sql` observa primero y solo actúa si se cumple la regla
(**≥ 10** tuplas muertas **y > 20 %** del total), con `VACUUM` simple (no bloqueante) o `ANALYZE`.
El umbral absoluto de 50 tuplas que trae autovacuum por defecto nunca se alcanza en tablas chicas:
con esa regla, `pedido` quedó con 11 tuplas muertas sobre 17 (64,71 %) y el semáforo decía `OK`.

**`ANALYZE` sí, y condicional.** Es la acción de mantenimiento elegida: no bloquea lecturas ni
escrituras y corrige el problema real detectado en este laboratorio (ver informe). Se ejecuta
solo en tablas sin estadísticas o con más del 10 % de filas modificadas desde el último analyze.

**Sin contraseñas en el repo.** `pg_dump` corre con `-w` (`--no-password`): si falta la
credencial, falla con mensaje claro en vez de quedarse esperando un prompt que en una tarea
programada se traduce en un proceso colgado.

## Seguridad del simulacro

`restore_test.ps1` se niega a ejecutarse si:

- la base destino es `foodstore`, `postgres`, `template0` o `template1`;
- el nombre destino no contiene `test` ni `restore`;
- el nombre destino no cumple `^[A-Za-z][A-Za-z0-9_]{0,62}$` (se usa sin comillas en `createdb`/`DROP`).

Solo dropea y recrea la base destino; `foodstore` no se toca. Antes de restaurar compara el
SHA256 del `.dump` con el registrado al generarlo y aborta si no coincide. `pg_restore` corre con
`--exit-on-error`: si falla una sentencia, el simulacro falla y borra la base parcial.

Rutas de fallo verificadas (evidencia incluida):

| Escenario | Resultado |
|---|---|
| Respaldo de una base inexistente | `BACKUP_FAIL`, exit code 1, sin archivo parcial (`backup_fallo_controlado.txt`) |
| `pg_dump` falla a mitad de la ejecución (`-CompressionLevel 99`) | `BACKUP_FAIL`, exit code 1, `.dump` y `.conteos.txt` borrados (`backup_fallo_pg_dump.txt`) |
| Intento de restaurar sobre `foodstore` | `RESTORE_FAIL`, exit code 1, negativa de seguridad (`restore_negativa_seguridad.txt`) |

## Programación (opcional)

Con el `.pgpass` configurado para la cuenta que ejecuta la tarea, el registro
se hace con el script incluido:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\programar_backup.ps1
# o con hora/nombre explícitos:
powershell ... -File .\scripts\programar_backup.ps1 -Time 00:30 -TaskName "FoodStore-Backup"

# Verificación
schtasks /Query /TN "FoodStore-Backup" /V /FO LIST
```

La restauración de prueba semanal **no** se programa: se corre a demanda para
poder medir el RTO.

> **Alcance de la restauración:** `restore_test.ps1` usa `pg_restore
> --no-owner --no-privileges`. Restaura datos y objetos, pero **no** los roles
> ni los grants de U5. Después de una recuperación real hay que reaplicar
> `unidades/U5/sql/roles.sql`. Es una limitación aceptada y documentada en el
> code review de U8 (hallazgo 9).

## Evidencia incluida

| Archivo | Contenido |
|---|---|
| `docs/evidencias/health_check_3_pre_mantenimiento.txt` | Salud antes de mantener: `pedido` con 11 tuplas muertas (64,71 %), `tablas_bloat = 1`, semáforo `ATENCION`. |
| `docs/evidencias/maintenance_3_ejecucion.txt` | Diagnóstico + 1 `VACUUM (VERBOSE, ANALYZE)` sobre `pedido` (11 → 0 tuplas muertas) + estado posterior `OK`. |
| `docs/evidencias/maintenance_4_idempotencia.txt` | Segunda corrida: 0 sentencias planificadas (idempotencia). |
| `docs/evidencias/health_check_4_post_mantenimiento.txt` | Salud después: `tablas_bloat = 0`, semáforo `OK`. |
| `docs/evidencias/backup_ejecucion_consola.txt` | Respaldo real: 26.584 bytes, 56 entradas TOC, SHA256 `80A22528…31F6F428`. |
| `docs/evidencias/backups_listado.txt` | Artefactos generados con tamaño y fecha. |
| `docs/evidencias/backup_toc.txt` | Índice del `.dump` (`pg_restore -l`). |
| `docs/evidencias/backup_fallo_controlado.txt` | Fallo de respaldo por base inexistente: `BACKUP_FAIL`, exit 1. |
| `docs/evidencias/backup_fallo_pg_dump.txt` | Fallo real de `pg_dump` (`-Z 99`): exit 1, `.dump` y `.conteos.txt` eliminados. |
| `docs/evidencias/restore_negativa_seguridad.txt` | El simulacro se niega a escribir sobre `foodstore`. |
| `docs/evidencias/restore_ejecucion_consola.txt` | Simulacro: 17 métricas OK, `comparacion=OK`, RTO 1,56 s y RPO 0,19 min. |
| `docs/evidencias/health_check_5_restore_test.txt` | `health_check` sobre la base restaurada: 5 tablas sin `ANALYZE`, `tablas_bloat = 0`. |
| `docs/evidencias/restore_20261029_121031_validacion.txt` | Validaciones mínimas + prueba funcional del procedimiento restaurado. |
| `docs/evidencias/restore_20261029_121031_pg_restore.txt` | Salida de `pg_restore`: archivo vacío porque no emitió ningún aviso. |
| `docs/evidencias/restore_20261029_121031_metricas.txt` | Huella de la base restaurada. |
| `logs/backup_20261029.log` / `logs/restore_20261029.log` | Logs operativos (incluyen las corridas fallidas de control). |

Las evidencias del intento anterior quedaron archivadas en
`docs/evidencias/historico_20261028/`, `logs/historico_20261028/` y `backups/historico_20261028/`.

## Nota de adaptación

El enunciado pide contar la tabla `cliente`; el modelo de Food Store usa **`usuario`** con el mismo
rol funcional. La métrica de la huella se llama `cliente_usuario` y `validacion_restore.sql` imprime
`cliente` con la aclaración "= tabla `usuario`".

## Limpieza

```powershell
psql -h localhost -U postgres -d postgres -c "DROP DATABASE IF EXISTS foodstore_restore_test WITH (FORCE);"
```
