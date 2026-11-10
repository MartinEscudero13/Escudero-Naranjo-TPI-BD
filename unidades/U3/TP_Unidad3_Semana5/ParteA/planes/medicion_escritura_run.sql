BEGIN;
INSERT INTO pedido (fecha, estado, forma_pago, usuario_id, total)
VALUES (CURRENT_DATE, 'PENDIENTE', 'EFECTIVO', 2, 0);
EXPLAIN (ANALYZE, TIMING OFF)
INSERT INTO detalle_pedido (cantidad, precio_unitario, subtotal, pedido_id, producto_id)
SELECT 1, pr.precio, pr.precio, currval('pedido_id_seq'), pr.id
FROM producto pr WHERE pr.eliminado = FALSE AND pr.disponible = TRUE AND pr.stock > 5 LIMIT 500;
ROLLBACK;
