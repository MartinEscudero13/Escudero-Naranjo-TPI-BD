-- =====================================================================
-- Martin Escudero y Lautaro Naranjo
-- Food Store — queries.sql
-- Una consulta resuelta y comentada por cada historia de usuario,
-- más las 6 consultas analíticas adicionales (A–F).
-- Ejecutar después de schema.sql + data.sql + objects.sql.
-- Los literales (ids, nombres, mails) están ajustados a data.sql.
-- =====================================================================

-- =====================================================================
-- ÉPICA 1 — Gestión de Categorías
-- =====================================================================

-- HU-CAT-01 — Listar categorías vigentes
SELECT id, nombre, descripcion
FROM   categoria
WHERE  eliminado = FALSE
ORDER  BY id;
-- Alternativa equivalente usando la vista:
-- SELECT * FROM v_categorias_vigentes ORDER BY id; 

-- HU-CAT-02 — Crear categoría (UNIQUE(nombre) evita duplicados)
INSERT INTO categoria(nombre, descripcion)
VALUES ('Sandwiches', 'Sandwiches y lomitos')
RETURNING id;

-- HU-CAT-03 — Editar categoría (0 filas si no existe o está eliminada)
UPDATE categoria
SET    nombre = 'Pizzas Artesanales', descripcion = 'Pizzas a la piedra'
WHERE  id = 1 AND eliminado = FALSE;

-- HU-CAT-04 — Eliminar categoría (baja lógica)
UPDATE categoria
SET    eliminado = TRUE
WHERE  id = 4 AND eliminado = FALSE;
-- La FK producto.categoria_id ON DELETE RESTRICT impide un DELETE físico
-- mientras existan productos asociados; la baja lógica no tiene ese problema.

-- =====================================================================
-- ÉPICA 2 — Gestión de Productos
-- =====================================================================

-- HU-PROD-01 — Listar productos vigentes con categoría (filtro opcional)
SELECT p.id, p.nombre, p.precio, p.stock, c.nombre AS categoria
FROM   producto p
JOIN   categoria c ON c.id = p.categoria_id
WHERE  p.eliminado = FALSE
-- AND  p.categoria_id = 1            -- filtro opcional por categoría
ORDER  BY p.id;

-- HU-PROD-02 — Crear producto validando categoría vigente
INSERT INTO producto(nombre, descripcion, precio, stock,
                      imagen, disponible, categoria_id)
SELECT 'Calzone', 'Pizza cerrada de jamón y queso', 3800.00, 12, NULL, TRUE, c.id
FROM   categoria c
WHERE  c.id = 1 AND c.eliminado = FALSE   -- garantiza categoría vigente
RETURNING id;

-- HU-PROD-03 — Editar producto (UPDATE parcial con COALESCE)
UPDATE producto
SET    precio = COALESCE(3300.00, precio),   -- NULL conservaría el valor
       stock  = COALESCE(NULL,    stock)
WHERE  id = 1 AND eliminado = FALSE;

-- HU-PROD-04 — Eliminar producto (baja lógica; no rompe detalles históricos)
UPDATE producto
SET    eliminado = TRUE
WHERE  id = 6 AND eliminado = FALSE;

-- =====================================================================
-- ÉPICA 3 — Gestión de Usuarios
-- =====================================================================

-- HU-USR-01 — Listar usuarios vigentes
SELECT id, nombre, apellido, mail, rol
FROM   usuario
WHERE  eliminado = FALSE
ORDER  BY id;

-- HU-USR-02 — Crear usuario (UNIQUE(mail) evita duplicados)
INSERT INTO usuario(nombre, apellido, mail, celular, contrasena)
VALUES ('Lucía', 'Torres', 'lucia.torres@mail.com', '2616666666', 'hash_lucia')
RETURNING id;   -- UNIQUE(mail) lanza error si el mail ya existe

-- HU-USR-03 — Editar usuario
UPDATE usuario
SET    celular = '2617654321'
WHERE  id = 2 AND eliminado = FALSE;

-- HU-USR-04 — Eliminar usuario (baja lógica; el historial se conserva)
UPDATE usuario
SET    eliminado = TRUE
WHERE  id = 4 AND eliminado = FALSE;

-- =====================================================================
-- ÉPICA 4 — Gestión de Pedidos y Detalles
-- =====================================================================

-- HU-PED-01 — Listar pedidos con filtro opcional por usuario
SELECT id, usuario, fecha, estado, forma_pago, total
FROM   v_pedidos_resumen
-- WHERE usuario_id = 2                 -- filtro opcional
ORDER  BY id;

-- HU-PED-02 — Crear pedido con detalles (transacción + triggers)
CALL sp_crear_pedido(
     2,                 -- usuario_id (debe estar vigente)
     'EFECTIVO',
     '[{"producto_id":1,"cantidad":2},
       {"producto_id":7,"cantidad":1}]'::jsonb);
-- Verificación: el trigger congela precio_unitario, calcula subtotal
-- y actualiza pedido.total automáticamente.
-- SELECT * FROM v_pedido_detalle WHERE pedido_id = (SELECT max(id) FROM pedido);

-- HU-PED-03 — Actualizar estado / forma de pago (el ENUM valida el valor)
UPDATE pedido
SET    estado = 'CONFIRMADO', forma_pago = 'TARJETA'
WHERE  id = 3 AND eliminado = FALSE;

-- HU-PED-04 — Eliminar pedido (baja lógica en pedido y sus detalles, atómica)
BEGIN;
    UPDATE detalle_pedido SET eliminado = TRUE WHERE pedido_id = 3;
    UPDATE pedido         SET eliminado = TRUE WHERE id = 3;
COMMIT;

-- =====================================================================
-- Consultas analíticas adicionales
-- Todas filtran por eliminado = FALSE para respetar el borrado lógico.
-- =====================================================================

-- A) Top 5 productos más vendidos (por cantidad)
SELECT pr.id, pr.nombre, SUM(dp.cantidad) AS unidades
FROM   detalle_pedido dp
JOIN   producto pr ON pr.id = dp.producto_id
WHERE  dp.eliminado = FALSE
GROUP  BY pr.id, pr.nombre
ORDER  BY unidades DESC
LIMIT  5;

-- B) Facturación por categoría y por mes
SELECT c.nombre AS categoria,
       date_trunc('month', ped.fecha) AS mes,
       SUM(dp.subtotal) AS facturado
FROM   detalle_pedido dp
JOIN   pedido   ped ON ped.id = dp.pedido_id AND ped.eliminado = FALSE
JOIN   producto pr  ON pr.id  = dp.producto_id
JOIN   categoria c  ON c.id   = pr.categoria_id
WHERE  dp.eliminado = FALSE
GROUP  BY c.nombre, date_trunc('month', ped.fecha)
ORDER  BY mes, facturado DESC;

-- C) Ranking de usuarios por gasto acumulado (función de ventana)
SELECT u.id, u.nombre || ' ' || u.apellido AS usuario,
       SUM(ped.total) AS gasto,
       RANK() OVER (ORDER BY SUM(ped.total) DESC) AS puesto
FROM   pedido ped
JOIN   usuario u ON u.id = ped.usuario_id
WHERE  ped.eliminado = FALSE
GROUP  BY u.id, u.nombre, u.apellido
ORDER  BY puesto;

-- D) Pedidos cuyo total supera el promedio general (subconsulta correlacionada)
SELECT id, total
FROM   pedido
WHERE  eliminado = FALSE
  AND  total > (SELECT AVG(total) FROM pedido WHERE eliminado = FALSE)
ORDER  BY total DESC;

-- E) Productos sin ventas (LEFT JOIN + IS NULL)
SELECT pr.id, pr.nombre
FROM   producto pr
LEFT   JOIN detalle_pedido dp
       ON dp.producto_id = pr.id AND dp.eliminado = FALSE
WHERE  pr.eliminado = FALSE
  AND  dp.id IS NULL
ORDER  BY pr.id;

-- F) Categorías con más de un producto vigente (GROUP BY + HAVING)
-- Cubre el requisito de HAVING: agrupa por categoría vigente y filtra
-- los grupos con COUNT > 1. Tras la corrida completa (incluye el Calzone
-- de HU-PROD-02 y las bajas de HU-CAT-04/HU-PROD-04) devuelve
-- Pizzas Artesanales (4), Bebidas (2) y Empanadas (2); Postres, con un
-- solo producto vigente, queda excluida.
SELECT c.nombre AS categoria, COUNT(p.id) AS cantidad
FROM   categoria c
JOIN   producto p ON p.categoria_id = c.id AND p.eliminado = FALSE
WHERE  c.eliminado = FALSE
GROUP  BY c.nombre
HAVING COUNT(p.id) > 1
ORDER  BY cantidad DESC;


