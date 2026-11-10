-- =====================================================================
-- Escudero / Naranjo — Food Store — TP Unidad 3 Semana 5, Parte B — views.sql
-- Vistas de reportes (specs en specs/ — misma definición que objects.sql,
-- sin drift; corre standalone tras schema.sql + data.sql).
-- =====================================================================

-- V1 — Productos vigentes con su categoría (spec: vista_productos_categoria).
CREATE OR REPLACE VIEW v_productos_vigentes AS
SELECT p.id, p.nombre, p.precio, p.stock, p.disponible,
       c.id    AS categoria_id,
       c.nombre AS categoria
FROM   producto p
JOIN   categoria c ON c.id = p.categoria_id
WHERE  p.eliminado = FALSE AND c.eliminado = FALSE;

-- V2 — Pedidos con datos del usuario, SIN contraseña (spec: vista_pedidos_usuario).
-- SEGURIDAD: expone solo nombre + apellido; nunca contrasena (ni mail/celular).
-- Puede otorgarse SELECT sobre esta vista sin dar acceso a la tabla usuario.
CREATE OR REPLACE VIEW v_pedidos_resumen AS
SELECT ped.id,
       ped.usuario_id,
       u.nombre || ' ' || u.apellido AS usuario,
       ped.fecha, ped.estado, ped.forma_pago, ped.total
FROM   pedido ped
JOIN   usuario u ON u.id = ped.usuario_id
WHERE  ped.eliminado = FALSE;

-- V3 — Detalle de pedido con nombre del producto (spec: vista_detalle_producto).
CREATE OR REPLACE VIEW v_pedido_detalle AS
SELECT dp.id,
       dp.pedido_id,
       pr.id     AS producto_id,
       pr.nombre AS producto,
       dp.cantidad, dp.precio_unitario, dp.subtotal
FROM   detalle_pedido dp
JOIN   producto pr ON pr.id = dp.producto_id
WHERE  dp.eliminado = FALSE;
