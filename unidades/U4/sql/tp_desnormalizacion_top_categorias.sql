-- =====================================================================
-- TP Unidad 4 — Parte 2: desnormalizacion controlada (Food Store)
-- Escudero / Naranjo — Base de Datos II
-- Contiene: estructura desnormalizada (vista materializada), mecanismo
-- de sincronizacion, consulta del reporte top-5 del dia y script de
-- auditoria de sincronia.
-- Ejecutar contra copia de trabajo poblada (ver informe §4).
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Agregado por dia y categoria.
-- ---------------------------------------------------------------------
DROP MATERIALIZED VIEW IF EXISTS mv_ventas_dia_categoria;

CREATE MATERIALIZED VIEW mv_ventas_dia_categoria AS
SELECT ped.fecha         AS fecha,
       c.nombre          AS categoria,
       SUM(dp.subtotal)  AS total_vendido,
       COUNT(*)          AS lineas
FROM   detalle_pedido dp
JOIN   pedido ped ON ped.id = dp.pedido_id
JOIN   producto pr ON pr.id = dp.producto_id
JOIN   categoria c ON c.id = pr.categoria_id
WHERE  dp.eliminado = FALSE
  AND  ped.eliminado = FALSE
GROUP  BY ped.fecha, c.nombre;

CREATE UNIQUE INDEX IF NOT EXISTS ux_mv_ventas_dia_cat
  ON mv_ventas_dia_categoria (fecha, categoria);

ANALYZE mv_ventas_dia_categoria;

-- ---------------------------------------------------------------------
-- 2. Sincronizacion: refresco periodico sin bloqueo de lecturas.
-- ---------------------------------------------------------------------
REFRESH MATERIALIZED VIEW CONCURRENTLY mv_ventas_dia_categoria;
-- Programacion sugerida (fuera de este script, una sola vez):
--   SELECT cron.schedule('mv_top_cat_1min', '*/1 * * * *',
--     'REFRESH MATERIALIZED VIEW CONCURRENTLY mv_ventas_dia_categoria');
-- Reversible sin perdida: DROP MATERIALIZED VIEW mv_ventas_dia_categoria
-- devuelve el sistema a la consulta original sobre las cuatro tablas.

-- ---------------------------------------------------------------------
-- 3. Reporte top-5 del dia.
-- ---------------------------------------------------------------------
SELECT categoria, total_vendido
FROM   mv_ventas_dia_categoria
WHERE  fecha = CURRENT_DATE
ORDER  BY total_vendido DESC
LIMIT  5;

-- ---------------------------------------------------------------------
-- 4. Auditoria (debe devolver 0 filas en ambas direcciones).
--    Se comparan AMBAS columnas agregadas (total_vendido y lineas):
--    comparar solo el total dejaria pasar un desvio en la cantidad de lineas.
-- ---------------------------------------------------------------------
SELECT categoria, total_vendido, lineas
FROM   mv_ventas_dia_categoria
WHERE  fecha = CURRENT_DATE
EXCEPT
SELECT c.nombre AS categoria,
       SUM(dp.subtotal) AS total_vendido,
       COUNT(*) AS lineas
FROM   detalle_pedido dp
JOIN   producto pr ON pr.id = dp.producto_id
JOIN   categoria c ON c.id = pr.categoria_id
JOIN   pedido ped ON ped.id = dp.pedido_id
WHERE  ped.fecha = CURRENT_DATE
  AND  dp.eliminado = FALSE
  AND  ped.eliminado = FALSE
GROUP  BY c.nombre;

-- Fuente menos MV:
SELECT c.nombre AS categoria,
       SUM(dp.subtotal) AS total_vendido,
       COUNT(*) AS lineas
FROM   detalle_pedido dp
JOIN   producto pr ON pr.id = dp.producto_id
JOIN   categoria c ON c.id = pr.categoria_id
JOIN   pedido ped ON ped.id = dp.pedido_id
WHERE  ped.fecha = CURRENT_DATE
  AND  dp.eliminado = FALSE
  AND  ped.eliminado = FALSE
GROUP  BY c.nombre
EXCEPT
SELECT categoria, total_vendido, lineas
FROM   mv_ventas_dia_categoria
WHERE  fecha = CURRENT_DATE;
