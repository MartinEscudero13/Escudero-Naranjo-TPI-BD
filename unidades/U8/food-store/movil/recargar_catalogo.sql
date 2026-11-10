-- =====================================================================
-- Food Store — TP8 · Unidad 8
-- Recarga del catálogo cacheado desde la última instantánea
--
-- Regla de baja lógica también en la tablet: si un producto desaparece
-- del servidor, NO se borra la fila de producto_cache; se marca
-- eliminado = 1. Así los borradores viejos conservan su referencia y el
-- catálogo disponible deja de mostrarlo, pero la fila queda para
-- auditoría y para que el semáforo pueda decir "dado de baja".
-- =====================================================================

PRAGMA foreign_keys = ON;

BEGIN;

-- 1. Productos que ya no vienen en la instantánea: baja lógica local.
UPDATE producto_cache
SET    eliminado  = 1,
       disponible = 0,
       fecha_copia = datetime('now')
WHERE  id NOT IN (SELECT producto_id FROM snapshot_servidor);

-- 2. Altas y actualizaciones. El WHERE true es necesario para que
--    SQLite no confunda el ON CONFLICT con la cláusula WHERE del SELECT.
INSERT INTO producto_cache
       (id, nombre, precio_centavos, stock_visto, disponible, eliminado, fecha_copia)
SELECT s.producto_id,
       s.nombre,
       s.precio_centavos,
       s.stock,
       CASE WHEN s.disponible IN ('t', '1') THEN 1 ELSE 0 END,
       CASE WHEN s.eliminado  IN ('t', '1') THEN 1 ELSE 0 END,
       COALESCE(s.fecha_copia, datetime('now'))
FROM   snapshot_servidor s
WHERE  true
ON CONFLICT(id) DO UPDATE SET
       nombre          = excluded.nombre,
       precio_centavos = excluded.precio_centavos,
       stock_visto     = excluded.stock_visto,
       disponible      = excluded.disponible,
       eliminado       = excluded.eliminado,
       fecha_copia     = excluded.fecha_copia;

COMMIT;

SELECT 'catálogo recargado' AS paso,
       count(*)             AS filas_cache,
       sum(eliminado)       AS filas_eliminadas,
       sum(disponible)      AS filas_disponibles
FROM   producto_cache;
