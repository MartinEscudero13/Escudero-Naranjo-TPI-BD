-- =====================================================================
-- Martin Escudero y Lautaro Naranjo
-- Food Store — TP Unidad 6 (Semana 10)
-- maintenance.sql — Revision de autovacuum/ANALYZE + accion justificada
--
-- Uso:
--   psql -h localhost -U postgres -d foodstore -P pager=off -f sql/maintenance.sql
--   (en Windows, o PowerShell, mejor redirigir la salida a docs/evidencias/)
--
-- CRITERIO DEL TP: VACUUM FULL NO se usa como mantenimiento periodico.
--   Motivo tecnico: toma un lock ACCESS EXCLUSIVE (bloquea lecturas y
--   escrituras de la tabla), reescribe la tabla completa y necesita
--   espacio libre igual al tamano de la tabla. Para una base operativa
--   el camino correcto es dejar actuar a autovacuum o usar VACUUM simple
--   (no bloqueante), y ANALYZE para refrescar estadisticas.
--
-- Este script es CONDICIONAL: primero observa, despues actua solo sobre
-- las tablas que cumplen la regla, y deja registro de lo que hizo.
-- =====================================================================

\set ON_ERROR_STOP on
\pset footer off
\echo 'Base conectada:' :DBNAME

\echo ''
\echo '=== 1. CONFIGURACION DE AUTOVACUUM ==='
SELECT name, setting, COALESCE(unit, '-') AS unidad
FROM pg_settings
WHERE name IN ('autovacuum',
               'autovacuum_naptime',
               'autovacuum_max_workers',
               'autovacuum_vacuum_threshold',
               'autovacuum_vacuum_scale_factor',
               'autovacuum_analyze_threshold',
               'autovacuum_analyze_scale_factor',
               'autovacuum_vacuum_cost_delay',
               'autovacuum_vacuum_cost_limit')
ORDER BY name;

\echo ''
\echo '  Regla de este plan: >= 10 tuplas muertas y > 20% del total.'

-- ---------------------------------------------------------------------
-- 2. Observacion: estado de cada tabla
-- ---------------------------------------------------------------------
\echo ''
\echo '=== 2. ESTADO OBSERVADO POR TABLA ==='
SELECT relname                                                             AS tabla,
       n_live_tup                                                          AS filas_vivas,
       n_dead_tup                                                          AS tuplas_muertas,
       COALESCE(round(100.0 * n_dead_tup / NULLIF(n_live_tup + n_dead_tup, 0), 2), 0)    AS pct_muertas,
       last_vacuum,
       last_autovacuum,
       last_analyze,
       last_autoanalyze,
       n_mod_since_analyze,
       pg_size_pretty(pg_total_relation_size(relid))                       AS tamano
FROM pg_stat_user_tables
ORDER BY n_dead_tup DESC, n_live_tup DESC, relname;

-- ---------------------------------------------------------------------
-- 3. Diagnostico: que tablas necesitan accion y por que
-- ---------------------------------------------------------------------
\echo ''
\echo '=== 3. DIAGNOSTICO ==='

-- 3.a Estadisticas nunca recolectadas o desactualizadas.
SELECT relname                                              AS tabla,
       n_live_tup                                           AS filas_vivas,
       n_mod_since_analyze                                  AS cambios_sin_analizar,
       last_analyze,
       last_autoanalyze,
       CASE
         WHEN last_analyze IS NULL AND last_autoanalyze IS NULL
              THEN 'NUNCA analizada: el planificador no tiene estadisticas'
         WHEN n_mod_since_analyze > GREATEST(50, (n_live_tup * 0.10)::int)
              THEN 'Mas del 10% de las filas cambio desde el ultimo ANALYZE'
       END                                                  AS motivo
FROM pg_stat_user_tables
WHERE (last_analyze IS NULL AND last_autoanalyze IS NULL)
   OR n_mod_since_analyze > GREATEST(50, (n_live_tup * 0.10)::int)
ORDER BY relname;

-- 3.b Tablas que si justificarian un VACUUM simple (no FULL).
SELECT relname                                              AS tabla,
       n_dead_tup                                           AS tuplas_muertas,
       COALESCE(round(100.0 * n_dead_tup / NULLIF(n_live_tup + n_dead_tup, 0), 2), 0) AS pct_muertas
FROM pg_stat_user_tables
WHERE n_dead_tup >= 10
  AND n_dead_tup > 0.20 * (n_live_tup + n_dead_tup)
ORDER BY n_dead_tup DESC;

\echo ''
\echo '  Si la consulta 3.b no devuelve filas, no hay bloat medible por'
\echo '  tuplas muertas y NO corresponde ejecutar VACUUM.'

-- ---------------------------------------------------------------------
-- 4. Accion de mantenimiento (condicional y segura)
-- ---------------------------------------------------------------------
\echo ''
\echo '=== 4. ACCION EJECUTADA ==='
\echo '  4.a) ANALYZE sobre tablas sin estadisticas o con mas del 10% de cambios.'

-- ANALYZE es seguro para produccion: no bloquea lecturas ni escrituras y
-- solo toma un lock SHARE UPDATE EXCLUSIVE. Se ejecuta solo donde hace falta.

-- 4.a.1) Que se va a ejecutar (queda escrito en la evidencia).
SELECT format('ANALYZE %I.%I;', schemaname, relname) AS sentencia_planificada
FROM pg_stat_user_tables
WHERE (last_analyze IS NULL AND last_autoanalyze IS NULL)
   OR n_mod_since_analyze > GREATEST(50, (n_live_tup * 0.10)::int)
ORDER BY relname;

-- 4.a.2) Ejecucion efectiva de esas sentencias.
SELECT format('ANALYZE %I.%I;', schemaname, relname) AS sentencia
FROM pg_stat_user_tables
WHERE (last_analyze IS NULL AND last_autoanalyze IS NULL)
   OR n_mod_since_analyze > GREATEST(50, (n_live_tup * 0.10)::int)
ORDER BY relname
\gexec

\echo '  4.b) VACUUM (no FULL) solo si hay >= 10 tuplas muertas y > 20% del total.'
\echo '       VACUUM simple no bloquea la tabla y devuelve espacio al propio motor.'

SELECT format('VACUUM (VERBOSE, ANALYZE) %I.%I;', schemaname, relname) AS sentencia
FROM pg_stat_user_tables
WHERE n_dead_tup >= 10
  AND n_dead_tup > 0.20 * (n_live_tup + n_dead_tup)
ORDER BY n_dead_tup DESC
\gexec

\echo ''
-- ---------------------------------------------------------------------
-- 5. Verificacion posterior
-- ---------------------------------------------------------------------
\echo ''
\echo '=== 5. ESTADO POST-MANTENIMIENTO ==='
SELECT relname                                                             AS tabla,
       n_live_tup                                                          AS filas_vivas,
       n_dead_tup                                                          AS tuplas_muertas,
       last_analyze,
       last_autoanalyze,
       n_mod_since_analyze,
       CASE
         WHEN last_analyze IS NULL AND last_autoanalyze IS NULL THEN 'SIN ESTADISTICAS'
         WHEN n_dead_tup >= 10 AND n_dead_tup > 0.20 * (n_live_tup + n_dead_tup) THEN 'REVISAR VACUUM'
         ELSE 'OK'
       END                                                                 AS semaforo
FROM pg_stat_user_tables
ORDER BY relname;

\echo ''
\echo '=== FIN maintenance ==='
