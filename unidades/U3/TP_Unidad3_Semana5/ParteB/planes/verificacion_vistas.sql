-- Verificación de equivalencia Parte B: vista vs consulta manual.
-- Cada bloque debe devolver 0 filas en ambas direcciones.

-- V1: productos vigentes con categoría
(SELECT p.id, p.nombre, p.precio, p.stock, p.disponible, c.id, c.nombre
 FROM producto p JOIN categoria c ON c.id = p.categoria_id
 WHERE p.eliminado = FALSE AND c.eliminado = FALSE
 EXCEPT SELECT * FROM v_productos_vigentes);
(SELECT * FROM v_productos_vigentes
 EXCEPT
 SELECT p.id, p.nombre, p.precio, p.stock, p.disponible, c.id, c.nombre
 FROM producto p JOIN categoria c ON c.id = p.categoria_id
 WHERE p.eliminado = FALSE AND c.eliminado = FALSE);

-- V2: pedidos con usuario (manual equivalente)
(SELECT ped.id, ped.usuario_id, u.nombre || ' ' || u.apellido, ped.fecha, ped.estado, ped.forma_pago, ped.total
 FROM pedido ped JOIN usuario u ON u.id = ped.usuario_id
 WHERE ped.eliminado = FALSE
 EXCEPT SELECT * FROM v_pedidos_resumen);
(SELECT * FROM v_pedidos_resumen
 EXCEPT
 SELECT ped.id, ped.usuario_id, u.nombre || ' ' || u.apellido, ped.fecha, ped.estado, ped.forma_pago, ped.total
 FROM pedido ped JOIN usuario u ON u.id = ped.usuario_id
 WHERE ped.eliminado = FALSE);

-- V3: detalle con nombre de producto
(SELECT dp.id, dp.pedido_id, pr.id, pr.nombre, dp.cantidad, dp.precio_unitario, dp.subtotal
 FROM detalle_pedido dp JOIN producto pr ON pr.id = dp.producto_id
 WHERE dp.eliminado = FALSE
 EXCEPT SELECT * FROM v_pedido_detalle);
(SELECT * FROM v_pedido_detalle
 EXCEPT
 SELECT dp.id, dp.pedido_id, pr.id, pr.nombre, dp.cantidad, dp.precio_unitario, dp.subtotal
 FROM detalle_pedido dp JOIN producto pr ON pr.id = dp.producto_id
 WHERE dp.eliminado = FALSE);

-- Seguridad V2: la vista no debe exponer contrasena (0 filas esperado)
SELECT column_name FROM information_schema.columns
WHERE table_schema = 'public' AND table_name = 'v_pedidos_resumen'
  AND column_name = 'contrasena';

-- Conteos testigo
SELECT (SELECT count(*) FROM v_productos_vigentes) AS v1,
       (SELECT count(*) FROM v_pedidos_resumen) AS v2,
       (SELECT count(*) FROM v_pedido_detalle) AS v3;
