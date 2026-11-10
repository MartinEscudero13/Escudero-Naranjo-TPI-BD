-- =====================================================================
-- Verificación final: la simulación de la tablet no creó pedidos ni
-- descontó stock en PostgreSQL.
--
-- Ejecutar ANTES de los casos y DESPUÉS del último semáforo. Los valores
-- deben ser idénticos. Los cambios de precio y la baja lógica son
-- preparaciones deliberadas del caso; no alteran estas métricas.
-- =====================================================================
SELECT
    (SELECT count(*)               FROM pedido)                       AS pedidos,
    (SELECT count(*)               FROM detalle_pedido)               AS detalles,
    (SELECT COALESCE(sum(stock), 0) FROM producto)                    AS stock_total,
    (SELECT COALESCE(sum(total), 0) FROM pedido WHERE eliminado = FALSE) AS total_vigente,
    (SELECT max(id)                FROM pedido)                       AS ultimo_pedido_id;
