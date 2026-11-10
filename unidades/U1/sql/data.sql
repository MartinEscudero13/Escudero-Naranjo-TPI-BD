-- =====================================================================
-- Martin Escudero y Lautaro Naranjo
-- Food Store — data.sql
-- Datos de ejemplo. Ejecutar después de schema.sql.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Categorías
-- ---------------------------------------------------------------------
INSERT INTO categoria (nombre, descripcion) VALUES
    ('Pizzas',     'Pizzas a la piedra y al molde'),
    ('Empanadas',  'Variedad de empanadas caseras'),
    ('Bebidas',    'Bebidas con y sin alcohol'),
    ('Postres',    'Postres y dulces');
-- id 5, ya dada de baja, para probar el filtro de soft delete
INSERT INTO categoria (nombre, descripcion, eliminado) VALUES
    ('Descontinuada', 'Categoría vieja que ya no se usa', TRUE);

-- ---------------------------------------------------------------------
-- Productos
-- ---------------------------------------------------------------------
INSERT INTO producto (nombre, descripcion, precio, stock, disponible, categoria_id) VALUES
    ('Muzzarella',    'Pizza clásica de muzzarella',      3200.00, 25, TRUE, 1),
    ('Fugazzeta',     'Pizza de cebolla',                  3500.00, 15, TRUE, 1),
    ('Napolitana',    'Pizza con tomate y ajo',            3600.00, 10, TRUE, 1),
    ('Carne',         'Empanada de carne cortada a cuchillo', 700.00, 100, TRUE, 2),
    ('Jamón y queso', 'Empanada de jamón y queso',           650.00,  80, TRUE, 2),
    ('Humita',        'Empanada de humita',                  650.00,   0, FALSE, 2),
    ('Coca-Cola 1.5L','Gaseosa línea Coca-Cola',            1800.00,  40, TRUE, 3),
    ('Agua sin gas',  'Botella 500ml',                        900.00,  60, TRUE, 3),
    ('Flan casero',   'Flan con dulce de leche',             1200.00,  20, TRUE, 4);
-- producto dado de baja (para probar que no rompe integridad histórica)
INSERT INTO producto (nombre, descripcion, precio, stock, disponible, categoria_id, eliminado) VALUES
    ('Promo vieja', 'Producto retirado del catálogo', 1000.00, 0, FALSE, 1, TRUE);

-- ---------------------------------------------------------------------
-- Usuarios
-- ---------------------------------------------------------------------
INSERT INTO usuario (nombre, apellido, mail, celular, contrasena, rol) VALUES
    ('Ana',    'Garis',     'ana.garis@mail.com',    '2611111111', 'hash_ana',    'ADMIN'),
    ('Juan',   'Pérez',     'juan.perez@mail.com',   '2612222222', 'hash_juan',   'USUARIO'),
    ('María',  'López',     'maria.lopez@mail.com',  '2613333333', 'hash_maria',  'USUARIO'),
    ('Carlos', 'Fernández', 'carlos.fdz@mail.com',   '2614444444', 'hash_carlos', 'USUARIO');
-- usuario dado de baja
INSERT INTO usuario (nombre, apellido, mail, celular, contrasena, rol, eliminado) VALUES
    ('Ex', 'Cliente', 'ex.cliente@mail.com', '2615555555', 'hash_ex', 'USUARIO', TRUE);

-- ---------------------------------------------------------------------
-- Pedidos y detalles
-- Se insertan "a mano" (sin sp_crear_pedido) porque data.sql se ejecuta
-- antes que objects.sql. subtotal se calcula aquí explícitamente; una vez
-- cargados objects.sql y sus triggers, cualquier alta posterior a través
-- de INSERT/CALL recalculará subtotal y total automáticamente.
-- ---------------------------------------------------------------------

-- Pedido 1: Juan compra 2 muzzarellas y 3 empanadas de carne
INSERT INTO pedido (fecha, estado, forma_pago, usuario_id, total) VALUES
    ('2026-06-01', 'TERMINADO', 'EFECTIVO', 2, 0);
INSERT INTO detalle_pedido (cantidad, precio_unitario, subtotal, pedido_id, producto_id) VALUES
    (2, 3200.00, 6400.00, 1, 1),
    (3,  700.00, 2100.00, 1, 4);
UPDATE pedido SET total = 8500.00 WHERE id = 1;

-- Pedido 2: María compra una fugazzeta y una coca
INSERT INTO pedido (fecha, estado, forma_pago, usuario_id, total) VALUES
    ('2026-06-05', 'CONFIRMADO', 'TARJETA', 3, 0);
INSERT INTO detalle_pedido (cantidad, precio_unitario, subtotal, pedido_id, producto_id) VALUES
    (1, 3500.00, 3500.00, 2, 2),
    (1, 1800.00, 1800.00, 2, 7);
UPDATE pedido SET total = 5300.00 WHERE id = 2;

-- Pedido 3: Carlos compra empanadas de jamón y queso, y un flan
INSERT INTO pedido (fecha, estado, forma_pago, usuario_id, total) VALUES
    ('2026-07-10', 'PENDIENTE', 'TRANSFERENCIA', 4, 0);
INSERT INTO detalle_pedido (cantidad, precio_unitario, subtotal, pedido_id, producto_id) VALUES
    (6, 650.00, 3900.00, 3, 5),
    (1, 1200.00, 1200.00, 3, 9);
UPDATE pedido SET total = 5100.00 WHERE id = 3;

-- Pedido 4: Juan hace un segundo pedido, grande, para superar el promedio
INSERT INTO pedido (fecha, estado, forma_pago, usuario_id, total) VALUES
    ('2026-07-15', 'TERMINADO', 'EFECTIVO', 2, 0);
INSERT INTO detalle_pedido (cantidad, precio_unitario, subtotal, pedido_id, producto_id) VALUES
    (3, 3600.00, 10800.00, 4, 3),
    (2, 1800.00,  3600.00, 4, 7);
UPDATE pedido SET total = 14400.00 WHERE id = 4;

-- Pedido 5: María, dado de baja lógica (para probar HU-PED-04)
INSERT INTO pedido (fecha, estado, forma_pago, usuario_id, total) VALUES
    ('2026-07-18', 'CANCELADO', 'EFECTIVO', 3, 0);
INSERT INTO detalle_pedido (cantidad, precio_unitario, subtotal, pedido_id, producto_id) VALUES
    (1, 700.00, 700.00, 5, 4);
UPDATE pedido SET total = 700.00 WHERE id = 5;
UPDATE detalle_pedido SET eliminado = TRUE WHERE pedido_id = 5;
UPDATE pedido         SET eliminado = TRUE WHERE id = 5;


