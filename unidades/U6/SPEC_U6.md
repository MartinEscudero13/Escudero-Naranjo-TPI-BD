# SPEC_U6 — Plan de respaldo y recuperación

**Food Store · Bases de Datos II · U6 (Semana 10)** — Escudero y Naranjo
PostgreSQL 18.6 · `foodstore` → `foodstore_restore_test`

## 1. Objetivo y alcance

Automatizar el ciclo mínimo de continuidad de `foodstore`: respaldar en formato restaurable, monitorear
salud, hacer mantenimiento condicional y **probar la restauración** midiendo RTO y RPO reales. La base
principal nunca se reemplaza en el simulacro. **Objetivos: RPO ≤ 24 h · RTO ≤ 15 min.**

**Incluye** respaldo lógico (`pg_dump -Fc`), chequeo de salud, mantenimiento condicional y ensayo de
restauración validado. **Excluye** PITR con archivado de WAL (`archive_mode = off`), réplica y respaldos
incrementales.

## 2. Tareas, frecuencia y criterio de terminación

| Tarea (script) | Frecuencia | Terminó bien cuando… → evidencia |
|---|---|---|
| Respaldo — `scripts/backup_foodstore.ps1` | Diaria (00:30) | `pg_dump` exit 0, archivo > 0 bytes, `pg_restore -l` lista ≥ 1 entrada y SHA256 registrado → `backups/*.dump` + `.sha256` + `.conteos.txt` |
| Salud — `sql/health_check.sql` | Diaria (07:00) | Corre sin error y el resumen da `OK` (o `ATENCION` con causa identificada) → `docs/evidencias/health_check_*.txt` |
| Mantenimiento — `sql/maintenance.sql` | Semanal | Sin tablas pendientes de `ANALYZE` y 0 tablas que justifiquen `VACUUM` simple (regla: ≥ 10 tuplas muertas y > 20 %) → `docs/evidencias/maintenance_*.txt` |
| Restauración — `scripts/restore_test.ps1` | Semanal | `pg_restore` exit 0, 17/17 métricas OK, inválidos = 0, `VALIDACION_GLOBAL: OK` → `logs/` + `docs/evidencias/restore_*` |

## 3. Reglas de seguridad (no negociables)

1. Sin contraseñas en los scripts: `PGPASSWORD` de la sesión o `%APPDATA%\postgresql\pgpass.conf`;
   `pg_dump -w` falla si falta la credencial en vez de esperar un prompt.
2. El respaldo es en formato **custom** (`-Fc`) para poder usar `pg_restore`.
3. La restauración se hace **solo** sobre `foodstore_restore_test`; el script rechaza `foodstore`,
   `postgres` y `template*`, y exige `test` o `restore` en el nombre del destino.
4. Las pruebas destructivas se ejecutan únicamente sobre bases descartables.
5. `VACUUM FULL` **prohibido** como mantenimiento periódico (lock `ACCESS EXCLUSIVE` + reescritura
   completa); se usa `ANALYZE` o `VACUUM` simple, justificado por el diagnóstico previo.
6. Todo script que falla devuelve **código de salida distinto de 0** y no deja artefactos parciales.

## 4. Supuestos y aceptación

**Supuestos:** base creada con `schema.sql` → `data.sql` → `objects.sql`; `usuario` = `cliente` del
enunciado; v16+ en el `PATH`. **Se acepta** cuando el `.dump` restaura sin errores, conteos y restricciones
coinciden, RTO/RPO quedan medidos y diferenciados, sin credenciales en los archivos y con el uso de
OpenCode documentado y verificado.
