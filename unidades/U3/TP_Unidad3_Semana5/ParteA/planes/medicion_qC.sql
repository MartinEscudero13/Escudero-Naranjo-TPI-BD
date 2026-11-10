-- Medición Q-C: historial por usuario (HU-PED-01). Igual flujo antes/después.
EXPLAIN (ANALYZE, BUFFERS, TIMING)
SELECT id, usuario, fecha, estado, forma_pago, total
FROM v_pedidos_resumen WHERE usuario_id = 42 ORDER BY id;
