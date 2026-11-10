-- =====================================================================
-- Martin Escudero y Lautaro Naranjo
-- Food Store — TP Unidad 6 (Semana 10)
-- metricas.sql — Huella verificable de la base (formato clave|valor)
--
-- Se usa DOS veces con la misma definicion:
--   - antes del respaldo, sobre foodstore        -> backups/*.conteos.txt
--   - despues de restaurar, sobre la base nueva  -> comparacion 1 a 1
-- Asi la comparacion no depende del ojo humano ni de copiar numeros.
--
-- Uso (siempre con -A -t -F '|' para que la salida sea parseable):
--   psql -d foodstore -A -t -F '|' -f sql/metricas.sql
--
-- Todas las metricas son enteros a proposito: cualquier diferencia es
-- un fallo objetivo del simulacro.
--
-- NOTA DE ADAPTACION: el enunciado del TP nombra la tabla `cliente`.
-- El modelo de Food Store usa `usuario` (mismo rol funcional), por eso
-- la metrica se llama `cliente_usuario`.
-- =====================================================================

\pset footer off
\set ON_ERROR_STOP on

-- 1. Conteo de filas por tabla (incluye filas dadas de baja logica:
--    el respaldo debe conservarlas).
SELECT 'categoria',        count(*) FROM categoria
UNION ALL
SELECT 'cliente_usuario',  count(*) FROM usuario
UNION ALL
SELECT 'producto',         count(*) FROM producto
UNION ALL
SELECT 'pedido',           count(*) FROM pedido
UNION ALL
SELECT 'detalle_pedido',   count(*) FROM detalle_pedido
UNION ALL
-- 2. Restricciones logicas del negocio (deben dar 0).
SELECT 'productos_invalidos',
       count(*) FROM producto
 WHERE precio < 0 OR stock < 0
UNION ALL
SELECT 'detalles_invalidos',
       count(*) FROM detalle_pedido
 WHERE cantidad <= 0 OR precio_unitario < 0
UNION ALL
-- 3. Consistencia del total desnormalizado de pedido (debe dar 0).
SELECT 'pedidos_descuadrados',
       count(*) FROM pedido p
 WHERE p.eliminado = FALSE
   AND p.total <> (SELECT COALESCE(SUM(d.subtotal), 0)
                     FROM detalle_pedido d
                    WHERE d.pedido_id = p.id
                      AND d.eliminado = FALSE)
UNION ALL
-- 4. Inventario de objetos: verifica que pg_restore trajo TODO el esquema,
--    no solo las filas.
SELECT 'obj_tablas',
       count(*) FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
 WHERE n.nspname = 'public' AND c.relkind = 'r'
UNION ALL
SELECT 'obj_vistas',
       count(*) FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
 WHERE n.nspname = 'public' AND c.relkind = 'v'
UNION ALL
SELECT 'obj_secuencias',
       count(*) FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
 WHERE n.nspname = 'public' AND c.relkind = 'S'
UNION ALL
SELECT 'obj_indices',
       count(*) FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
 WHERE n.nspname = 'public' AND c.relkind = 'i'
UNION ALL
SELECT 'obj_triggers',
       count(*) FROM pg_trigger WHERE NOT tgisinternal
UNION ALL
SELECT 'obj_funciones',
       count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
 WHERE n.nspname = 'public'
UNION ALL
SELECT 'obj_fk',
       count(*) FROM pg_constraint WHERE contype = 'f'
UNION ALL
SELECT 'obj_check',
       count(*) FROM pg_constraint WHERE contype = 'c'
UNION ALL
SELECT 'obj_enums',
       count(*) FROM pg_type t JOIN pg_namespace n ON n.oid = t.typnamespace
 WHERE n.nspname = 'public' AND t.typtype = 'e'
ORDER BY 1;
