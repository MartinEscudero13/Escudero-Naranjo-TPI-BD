-- TP Unidad 7 — Food Store
-- Escudero Martín y Naranjo Lautaro
--
-- psql -U postgres -d foodstore -f consultas_postgresql.sql
--
-- Requiere que foodstore se haya construido con:
--   schema.sql -> data.sql -> objects.sql -> queries.sql
-- queries.sql crea el pedido 6 (sp_crear_pedido), actualiza producto 1 a 3300.00
-- y da de baja el pedido 3 con sus líneas. Sin ese paso la fuente tiene 5 pedidos
-- y 9 líneas, y el pedido 6 no existe.

\echo '== Versión del motor =='
SELECT version();

-- Esquema real de las tablas involucradas
\echo '== Esquema: pedido =='
\d pedido
\echo '== Esquema: detalle_pedido =='
\d detalle_pedido
\echo '== Esquema: usuario =='
\d usuario
\echo '== Esquema: producto =='
\d producto
\echo '== Esquema: categoria =='
\d categoria

-- Estado de la fuente al 2026-11-02
\echo '== Pedidos de la fuente =='
SELECT p.id, p.fecha, p.estado, p.forma_pago, p.total,
       p.usuario_id, p.eliminado,
       u.nombre, u.apellido, u.mail
FROM pedido p
JOIN usuario u ON u.id = p.usuario_id
ORDER BY p.id;

\echo '== Detalle de pedidos de la fuente =='
SELECT dp.id, dp.pedido_id, dp.producto_id, pr.nombre,
       dp.cantidad, dp.precio_unitario, dp.subtotal, dp.eliminado
FROM detalle_pedido dp
JOIN producto pr ON pr.id = dp.producto_id
ORDER BY dp.id;

-- total = suma de subtotales de líneas activas (eliminado = FALSE)
\echo '== Consistencia de totales =='
SELECT p.id,
       p.total,
       COALESCE(SUM(dp.subtotal) FILTER (WHERE dp.eliminado = FALSE), 0) AS suma_activa,
       COALESCE(SUM(dp.subtotal), 0) AS suma_total,
       (p.total = COALESCE(SUM(dp.subtotal) FILTER (WHERE dp.eliminado = FALSE), 0)) AS cumple_regla
FROM pedido p
LEFT JOIN detalle_pedido dp ON dp.pedido_id = p.id
GROUP BY p.id, p.total
ORDER BY p.id;

-- Equivalente a b) de MongoDB
\echo '== b) Pedidos activos en estado TERMINADO =='
SELECT p.id AS pedido_id, p.estado, p.total
FROM pedido p
WHERE p.estado = 'TERMINADO'
  AND p.eliminado = FALSE
ORDER BY p.id;

-- Equivalente a c) de MongoDB
-- Se usa producto_id (clave estable) y no se filtra pr.eliminado: el pedido es
-- histórico y debe sobrevivir a una baja posterior del producto. Así la consulta
-- es estrictamente equivalente al $elemMatch sobre producto_id de MongoDB.
\echo '== c) Pedidos activos con Coca-Cola 1.5L =='
SELECT DISTINCT p.id AS pedido_id, p.estado, pr.nombre AS producto
FROM pedido p
JOIN detalle_pedido dp ON dp.pedido_id = p.id
JOIN producto pr       ON pr.id = dp.producto_id
WHERE dp.producto_id = 7
  AND p.eliminado  = FALSE
  AND dp.eliminado = FALSE
ORDER BY p.id;

-- Triggers y funciones de integridad
\echo '== Funciones y triggers de integridad =='
\df+ fn_set_subtotal
\sf fn_set_subtotal
\df+ fn_recalcular_total
\sf fn_recalcular_total
\d detalle_pedido

-- INSERT con precio NULL → trigger completa el precio del catálogo y calcula subtotal.
-- Luego se cambia el precio del catálogo: el detalle ya grabado no debe moverse.
-- La transacción se revierte, no quedan cambios en la base.
\echo '== Prueba: alta de detalle con precio NULL y cambio posterior del catálogo =='
BEGIN;

INSERT INTO detalle_pedido (cantidad, precio_unitario, subtotal, pedido_id, producto_id)
VALUES (1, NULL, 0, 6, 8);

SELECT dp.id, dp.pedido_id, dp.producto_id, dp.cantidad,
       dp.precio_unitario, dp.subtotal, pr.precio AS precio_catalogo
FROM detalle_pedido dp
JOIN producto pr ON pr.id = dp.producto_id
WHERE dp.pedido_id = 6 AND dp.producto_id = 8;

UPDATE producto SET precio = 1500.00 WHERE id = 8;

SELECT dp.id, dp.pedido_id, dp.producto_id, dp.cantidad,
       dp.precio_unitario, dp.subtotal, pr.precio AS precio_catalogo
FROM detalle_pedido dp
JOIN producto pr ON pr.id = dp.producto_id
WHERE dp.pedido_id = 6 AND dp.producto_id = 8;

ROLLBACK;

\echo '== Totales recalculados por función =='
SELECT id AS pedido_id, total AS total_almacenado,
       calcular_total_pedido(id) AS total_calculado
FROM pedido
ORDER BY id;
