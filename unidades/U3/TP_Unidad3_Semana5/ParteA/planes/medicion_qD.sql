-- Medición Q-D: ranking de usuarios por gasto acumulado (analítica C de queries.sql).
-- Agregación total sobre pedido (200k): se espera Seq Scan + GroupAggregate
-- antes y después (el índice por usuario no evita leer el 100%).
EXPLAIN (ANALYZE, BUFFERS, TIMING OFF)
SELECT u.id, u.nombre || ' ' || u.apellido AS usuario,
       SUM(ped.total) AS gasto,
       RANK() OVER (ORDER BY SUM(ped.total) DESC) AS puesto
FROM pedido ped
JOIN usuario u ON u.id = ped.usuario_id
WHERE ped.eliminado = FALSE
GROUP BY u.id, u.nombre, u.apellido
ORDER BY puesto;
