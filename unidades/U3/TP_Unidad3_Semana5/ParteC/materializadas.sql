-- =====================================================================
-- Escudero / Naranjo — Food Store — TP Unidad 3 Semana 5, Parte C — materializadas.sql
-- Vista materializada del reporte agregado costoso (analítica B).
-- Spec fuente: specs/vista_materializada_facturacion.md.
-- Corre tras views.sql. Solo lectura de tablas base + objeto nuevo.
-- =====================================================================

-- MV-C — Facturación por categoría y mes, con datos desde la creación.
DROP MATERIALIZED VIEW IF EXISTS mv_facturacion_categoria_mes;

CREATE MATERIALIZED VIEW mv_facturacion_categoria_mes AS
SELECT c.nombre AS categoria,
       (date_trunc('month', ped.fecha))::date AS mes,
       SUM(dp.subtotal) AS facturado,
       COUNT(*) AS lineas
FROM   detalle_pedido dp
JOIN   pedido   ped ON ped.id = dp.pedido_id AND ped.eliminado = FALSE
JOIN   producto pr  ON pr.id  = dp.producto_id
JOIN   categoria c  ON c.id   = pr.categoria_id
WHERE  dp.eliminado = FALSE
GROUP  BY c.nombre, (date_trunc('month', ped.fecha))::date
WITH DATA;

-- Índice único sobre la clave del reporte: PostgreSQL lo exige para permitir
-- REFRESH MATERIALIZED VIEW CONCURRENTLY, y además acelera el acceso
-- por categoría/mes.
CREATE UNIQUE INDEX IF NOT EXISTS ux_mv_facturacion_cat_mes
    ON mv_facturacion_categoria_mes (categoria, mes);

-- Uso:
--   SELECT * FROM mv_facturacion_categoria_mes ORDER BY mes, facturado DESC;
--   REFRESH MATERIALIZED VIEW CONCURRENTLY mv_facturacion_categoria_mes;
