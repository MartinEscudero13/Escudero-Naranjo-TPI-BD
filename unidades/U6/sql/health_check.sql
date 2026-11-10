-- =====================================================================
-- Martin Escudero y Lautaro Naranjo
-- Food Store — TP Unidad 6 (Semana 10)
-- health_check.sql — Chequeo de salud de la base (solo lectura)
--
-- Uso:
--   psql -h localhost -U postgres -d foodstore -P pager=off -f sql/health_check.sql
--   psql ... -d foodstore_restore_test -v db_name=foodstore_restore_test -f sql/health_check.sql
--
-- Por defecto audita la base `foodstore`; si se pasa -v db_name=... se
-- audita la indicada. El script NO modifica datos: solo consulta catalogos
-- y vistas de estadisticas.
-- =====================================================================

\set ON_ERROR_STOP on
\if :{?db_name}
\else
  \set db_name foodstore
\endif

\pset footer off

-- ---------------------------------------------------------------------
-- 0. Contexto de ejecucion
-- ---------------------------------------------------------------------
\echo ''
\echo '=== 0. CONTEXTO ==='
SELECT current_database()                        AS base_conectada,
       :'db_name'                                AS base_objetivo,
       current_user                              AS usuario,
       current_setting('server_version')         AS version_motor,
       now()                                     AS momento_ejecucion;

SELECT CASE
         WHEN current_database() = :'db_name' THEN 'OK: conectado a la base objetivo'
         ELSE 'ADVERTENCIA: el control 3 y 4 miden la base conectada; usar -d ' || :'db_name'
       END AS chequeo_conexion;

-- ---------------------------------------------------------------------
-- 1. CONTROL 1: tamano de la base
-- ---------------------------------------------------------------------
\echo ''
\echo '=== 1. TAMANO DE LA BASE ==='
SELECT :'db_name'                                          AS base,
       pg_size_pretty(pg_database_size(:'db_name'))        AS tamano_total,
       pg_database_size(:'db_name')                        AS bytes;

SELECT relname                                              AS tabla,
       pg_size_pretty(pg_total_relation_size(relid))        AS tamano_total,
       pg_size_pretty(pg_relation_size(relid))              AS solo_datos,
       pg_size_pretty(pg_indexes_size(relid))               AS indices,
       n_live_tup                                           AS filas_estimadas,
       pg_size_pretty(
           CASE WHEN n_live_tup > 0
                THEN pg_total_relation_size(relid) / n_live_tup
                ELSE 0 END)                                 AS bytes_por_fila
FROM pg_stat_user_tables
ORDER BY pg_total_relation_size(relid) DESC;

-- ---------------------------------------------------------------------
-- 2. CONTROL 2: actividad de conexiones
-- ---------------------------------------------------------------------
\echo ''
\echo '=== 2. ACTIVIDAD DE CONEXIONES ==='
SELECT numbackends                                                       AS conexiones_actuales,
       (SELECT setting::int FROM pg_settings WHERE name = 'max_connections') AS max_conexiones,
       round(100.0 * numbackends
             / NULLIF((SELECT setting::int FROM pg_settings WHERE name = 'max_connections'), 0), 1)
                                                                         AS pct_uso_conexiones,
       xact_commit,
       xact_rollback,
       round(100.0 * xact_rollback
             / NULLIF(xact_commit + xact_rollback, 0), 2)                AS pct_rollback,
       deadlocks,
       conflicts,
       temp_files,
       pg_size_pretty(temp_bytes)                                        AS temp_bytes,
       round(100.0 * blks_hit / NULLIF(blks_hit + blks_read, 0), 2)       AS cache_hit_pct,
       stats_reset
FROM pg_stat_database
WHERE datname = current_database();

-- Conexiones por estado: permite ver sesiones colgadas o en espera.
SELECT COALESCE(state, '(sin estado)')  AS estado,
       count(*)                         AS sesiones,
       GREATEST(max(now() - COALESCE(state_change, backend_start)), interval '0') AS antiguedad_estado_max
FROM pg_stat_activity
WHERE datname = current_database()
GROUP BY 1
ORDER BY 2 DESC;

-- ---------------------------------------------------------------------
-- 3. CONTROL 3: estado de las tablas (tuplas muertas y estadisticas)
-- ---------------------------------------------------------------------
\echo ''
\echo '=== 3. ESTADO DE TABLAS ==='
SELECT relname                                                          AS tabla,
       n_live_tup                                                       AS filas_vivas,
       n_dead_tup                                                       AS tuplas_muertas,
       COALESCE(round(100.0 * n_dead_tup / NULLIF(n_live_tup + n_dead_tup, 0), 2), 0) AS pct_muertas,
       last_autovacuum,
       last_autoanalyze,
       n_mod_since_analyze,
       seq_scan,
       idx_scan,
       CASE
         WHEN last_analyze IS NULL AND last_autoanalyze IS NULL AND n_live_tup = 0
              THEN 'SIN ESTADISTICAS: nunca se ejecuto ANALYZE (estimacion n_live_tup = 0)'
         WHEN last_analyze IS NULL AND last_autoanalyze IS NULL
              THEN 'SIN ESTADISTICAS: nunca se ejecuto ANALYZE'
         WHEN n_dead_tup >= 10 AND n_dead_tup > 0.20 * (n_live_tup + n_dead_tup)
              THEN 'REVISAR: VACUUM simple (nunca VACUUM FULL)'
         WHEN n_mod_since_analyze > GREATEST(50, (n_live_tup * 0.10)::int)
              THEN 'REVISAR: ANALYZE desactualizado'
         ELSE 'OK'
       END                                                              AS semaforo
FROM pg_stat_user_tables
ORDER BY n_dead_tup DESC, relname;

-- Tablas sin estadisticas: el planificador estima a ciegas.
SELECT count(*) FILTER (WHERE last_analyze IS NULL AND last_autoanalyze IS NULL) AS tablas_sin_estadisticas,
       count(*)                                                                  AS tablas_usuario
FROM pg_stat_user_tables;

-- ---------------------------------------------------------------------
-- 4. CONTROL 4: consultas activas y bloqueos
-- ---------------------------------------------------------------------
\echo ''
\echo '=== 4. CONSULTAS ACTIVAS ==='
SELECT pid,
       COALESCE(usename, '-')                                AS usuario,
       COALESCE(application_name, '-')                       AS aplicacion,
       COALESCE(client_addr::text, 'local')                  AS origen,
       state,
       COALESCE(wait_event_type || '/' || wait_event, '-')   AS espera,
       now() - xact_start                                    AS edad_transaccion,
       now() - query_start                                   AS duracion_query,
       left(regexp_replace(query, '\s+', ' ', 'g'), 90)       AS consulta
FROM pg_stat_activity
WHERE datname = current_database()
  AND pid <> pg_backend_pid()
  AND state <> 'idle'
ORDER BY xact_start NULLS LAST;

-- Sesiones que bloquean a otras (espera de lock real).
SELECT pid,
       pg_blocking_pids(pid)                                 AS bloqueado_por_pid,
       state,
       COALESCE(wait_event_type || '/' || wait_event, '-')    AS espera,
       left(regexp_replace(query, '\s+', ' ', 'g'), 80)       AS consulta
FROM pg_stat_activity
WHERE datname = current_database()
  AND cardinality(pg_blocking_pids(pid)) > 0;

-- Consultas de mas de 5 minutos y transacciones abiertas sin actividad.
SELECT count(*) FILTER (WHERE state <> 'idle' AND now() - query_start > interval '5 minutes')
                                                                   AS consultas_mayores_5min,
       count(*) FILTER (WHERE state = 'idle in transaction'
                          AND now() - state_change > interval '5 minutes')
                                                                   AS idle_in_transaction_5min
FROM pg_stat_activity
WHERE datname = current_database()
  AND pid <> pg_backend_pid();

-- ---------------------------------------------------------------------
-- 5. CONTROL 5 (complementario): configuracion de respaldo / PITR
-- ---------------------------------------------------------------------
\echo ''
\echo '=== 5. CONFIGURACION DE RESPALDO ==='
SELECT name, setting
FROM pg_settings
WHERE name IN ('wal_level', 'archive_mode', 'archive_command',
               'archive_timeout', 'max_wal_size', 'fsync', 'full_page_writes')
ORDER BY name;

SELECT last_archived_wal     AS ultimo_wal_archivado,
       last_archived_time    AS ultima_fecha_archivado,
       failed_count          AS archivados_fallidos,
       last_failed_wal       AS ultimo_wal_fallido
FROM pg_stat_archiver;

\echo ''
\echo '  NOTA: con archive_mode = off no hay PITR; la granularidad del'
\echo '  respaldo es la del ultimo dump (RPO = edad del dump).'

-- ---------------------------------------------------------------------
-- 6. Resumen / semaforo general
-- ---------------------------------------------------------------------
\echo ''
\echo '=== 6. RESUMEN ==='
WITH c AS (
    SELECT (SELECT setting::int FROM pg_settings WHERE name = 'max_connections')   AS max_conn,
           (SELECT numbackends FROM pg_stat_database
             WHERE datname = current_database())                                   AS conn,
           (SELECT COALESCE(sum(n_dead_tup), 0) FROM pg_stat_user_tables)          AS tuplas_muertas,
           (SELECT count(*) FROM pg_stat_user_tables
             WHERE last_analyze IS NULL AND last_autoanalyze IS NULL)              AS sin_stats,
           (SELECT count(*) FROM pg_stat_user_tables
             WHERE n_dead_tup >= 10 AND n_dead_tup > 0.20 * (n_live_tup + n_dead_tup)) AS tablas_bloat,
           (SELECT count(*) FROM pg_stat_activity
             WHERE datname = current_database() AND state <> 'idle'
               AND now() - query_start > interval '5 minutes')                      AS consultas_largas,
           (SELECT count(*) FROM pg_stat_activity
             WHERE datname = current_database() AND state = 'idle in transaction'
               AND now() - state_change > interval '5 minutes')                     AS idle_tx,
           (SELECT setting FROM pg_settings WHERE name = 'archive_mode')           AS archive_mode,
           (SELECT count(*) FROM pg_stat_activity
             WHERE datname = current_database()
               AND cardinality(pg_blocking_pids(pid)) > 0)                          AS bloqueos
)
SELECT conn || ' / ' || max_conn       AS conexiones,
       tuplas_muertas,
       tablas_bloat,
       sin_stats                       AS tablas_sin_estadisticas,
       consultas_largas,
       idle_tx,
       bloqueos,
       archive_mode,
       CASE
         WHEN bloqueos > 0 OR idle_tx > 0 OR conn::numeric > 0.90 * max_conn THEN 'CRITICO'
         WHEN sin_stats > 0 OR tablas_bloat > 0 OR consultas_largas > 0 OR tuplas_muertas > 500 THEN 'ATENCION'
         ELSE 'OK'
       END                             AS estado_general
FROM c;

\echo ''
\echo '=== FIN health_check ==='
