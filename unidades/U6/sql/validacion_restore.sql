-- =====================================================================
-- Martin Escudero y Lautaro Naranjo
-- Food Store — TP Unidad 6 (Semana 10)
-- validacion_restore.sql — Validaciones minimas post-restauracion
--
-- Se ejecuta SIEMPRE sobre la base descartable:
--   psql -h localhost -U postgres -d foodstore_restore_test \
--        -P pager=off -f sql/validacion_restore.sql
--
-- Este script es de solo lectura y falla ruidosamente si se corre sobre
-- `foodstore`: el simulacro no debe tocar la base principal.
--
-- NOTA DE ADAPTACION: el enunciado pide contar `cliente`; el modelo de
-- Food Store tiene `usuario`, que cumple ese rol. Se valida `usuario`.
-- =====================================================================

\set ON_ERROR_STOP on
\pset footer off

-- Guarda de seguridad: validar solo bases descartables.
DO $$
BEGIN
    IF current_database() = 'foodstore' THEN
        RAISE EXCEPTION 'validacion_restore.sql no debe ejecutarse sobre la base principal (foodstore)';
    END IF;
    IF current_database() NOT LIKE '%restore%' AND current_database() NOT LIKE '%test%' THEN
        RAISE EXCEPTION 'La base % no parece descartable: el nombre debe contener restore o test',
                        current_database();
    END IF;
END
$$;

\echo ''
\echo '=============================================================='
\echo ' VALIDACIONES POST-RESTAURACION'
SELECT current_database() AS base_validada, now() AS momento;
\echo '=============================================================='

-- ---------------------------------------------------------------------
-- 1. Conteo de filas por tabla (se compara contra el pre-respaldo)
-- ---------------------------------------------------------------------
\echo ''
\echo '--- 1. CONTEO DE FILAS ---'
\echo '  (cliente = tabla usuario: adaptacion documentada del modelo Food Store)'
SELECT 'categoria'      AS tabla, count(*) AS filas FROM categoria
UNION ALL
SELECT 'cliente',                  count(*) FROM usuario
UNION ALL
SELECT 'producto',                 count(*) FROM producto
UNION ALL
SELECT 'pedido',                   count(*) FROM pedido
UNION ALL
SELECT 'detalle_pedido',           count(*) FROM detalle_pedido
ORDER BY 1;

-- Filas por estado de borrado logico: el respaldo debe conservar tambien
-- las filas dadas de baja (si se perdieran, el conteo total no cerraria).
SELECT 'categoria'      AS tabla,
       count(*) FILTER (WHERE eliminado) AS eliminadas,
       count(*) FILTER (WHERE NOT eliminado) AS vigentes FROM categoria
UNION ALL
SELECT 'usuario',  count(*) FILTER (WHERE eliminado), count(*) FILTER (WHERE NOT eliminado) FROM usuario
UNION ALL
SELECT 'producto', count(*) FILTER (WHERE eliminado), count(*) FILTER (WHERE NOT eliminado) FROM producto
UNION ALL
SELECT 'pedido',   count(*) FILTER (WHERE eliminado), count(*) FILTER (WHERE NOT eliminado) FROM pedido
ORDER BY 1;

-- ---------------------------------------------------------------------
-- 2. Restricciones logicas: productos y detalles invalidos (deben ser 0)
-- ---------------------------------------------------------------------
\echo ''
\echo '--- 2. RESTRICCIONES LOGICAS (esperado: 0 y 0) ---'
SELECT (SELECT count(*) FROM producto
         WHERE precio < 0 OR stock < 0)                       AS productos_invalidos,
       (SELECT count(*) FROM detalle_pedido
         WHERE cantidad <= 0 OR precio_unitario < 0)          AS detalles_invalidos,
       CASE WHEN (SELECT count(*) FROM producto
                   WHERE precio < 0 OR stock < 0) = 0
             AND (SELECT count(*) FROM detalle_pedido
                   WHERE cantidad <= 0 OR precio_unitario < 0) = 0
            THEN 'OK'
            ELSE 'FALLO'
       END                                                    AS resultado;

-- ---------------------------------------------------------------------
-- 3. Consistencia del total desnormalizado (pedido.total vs suma)
-- ---------------------------------------------------------------------
\echo ''
\echo '--- 3. CONSISTENCIA pedido.total (esperado: 0 descuadres) ---'
SELECT count(*) AS pedidos_vigentes,
       count(*) FILTER (
           WHERE p.total <> (SELECT COALESCE(SUM(d.subtotal), 0)
                               FROM detalle_pedido d
                              WHERE d.pedido_id = p.id
                                AND d.eliminado = FALSE)
       ) AS pedidos_descuadrados
FROM pedido p
WHERE p.eliminado = FALSE;

-- ---------------------------------------------------------------------
-- 4. Objetos restaurados (esquema completo, no solo datos)
-- ---------------------------------------------------------------------
\echo ''
\echo '--- 4. OBJETOS RESTAURADOS ---'
SELECT (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
         WHERE n.nspname = 'public' AND c.relkind = 'r')    AS tablas,
       (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
         WHERE n.nspname = 'public' AND c.relkind = 'v')    AS vistas,
       (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
         WHERE n.nspname = 'public' AND c.relkind = 'i')    AS indices,
       (SELECT count(*) FROM pg_trigger WHERE NOT tgisinternal) AS triggers,
       (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
         WHERE n.nspname = 'public')                        AS funciones,
       (SELECT count(*) FROM pg_constraint WHERE contype = 'f') AS foreign_keys;

-- ---------------------------------------------------------------------
-- 5. Verificacion funcional: la logica restaurada funciona
--    (sp_crear_pedido + triggers de total, dentro de una transaccion
--     que revierte las FILAS; las secuencias no son transaccionales y
--     pueden quedar avanzadas, sin afectar a foodstore).
-- ---------------------------------------------------------------------
\echo ''
\echo '--- 5. PRUEBA FUNCIONAL DEL PROCEDIMIENTO (se revierte) ---'
BEGIN;

SELECT count(*) AS pedidos_antes FROM pedido;

CALL sp_crear_pedido(1, 'EFECTIVO', '[{"producto_id":1,"cantidad":2}]'::jsonb);

SELECT p.id                          AS pedido_creado,
       p.total                       AS total_calculado,
       (SELECT COALESCE(SUM(d.subtotal), 0)
          FROM detalle_pedido d
         WHERE d.pedido_id = p.id)   AS suma_detalles,
       CASE WHEN p.total = (SELECT COALESCE(SUM(d.subtotal), 0)
                              FROM detalle_pedido d
                             WHERE d.pedido_id = p.id)
            THEN 'OK: triggers restaurados'
            ELSE 'FALLO: total no recalculado'
       END                           AS resultado
FROM pedido p
WHERE p.id = (SELECT max(id) FROM pedido);

ROLLBACK;

SELECT count(*) AS pedidos_despues_rollback FROM pedido;

-- ---------------------------------------------------------------------
-- 6. Resumen final
-- ---------------------------------------------------------------------
\echo ''
\echo '=============================================================='
SELECT CASE
         WHEN (SELECT count(*) FROM producto WHERE precio < 0 OR stock < 0) = 0
          AND (SELECT count(*) FROM detalle_pedido
                WHERE cantidad <= 0 OR precio_unitario < 0) = 0
          AND (SELECT count(*) FROM pedido p
                WHERE p.eliminado = FALSE
                  AND p.total <> (SELECT COALESCE(SUM(d.subtotal), 0)
                                    FROM detalle_pedido d
                                   WHERE d.pedido_id = p.id
                                     AND d.eliminado = FALSE)) = 0
            THEN 'VALIDACION_GLOBAL: OK'
            ELSE 'VALIDACION_GLOBAL: FALLO'
       END AS resultado_global;
\echo '=============================================================='
