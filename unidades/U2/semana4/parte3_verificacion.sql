-- =====================================================================
-- Martin Escudero y Lautaro Naranjo
-- Food Store — unidades/U2/semana4/parte3_verificacion.sql (TP Semana 4, Parte 3)
-- Verificación de equivalencia con doble EXCEPT (0 filas en ambos
-- sentidos = equivalentes) + conteos y muestra. Solo lectura.
-- Ejecutar contra copia_trabajo (o foodstore).
-- =====================================================================

-- ---------------------------------------------------------------------
-- (a) Ranking: A1 EXCEPT A2 (debe dar 0 filas)
-- ---------------------------------------------------------------------
(SELECT u.id,
       u.nombre || ' ' || u.apellido AS nombre_completo,
       SUM(ped.total) AS gasto,
       RANK() OVER (ORDER BY SUM(ped.total) DESC) AS puesto
FROM   usuario u
JOIN   pedido ped ON ped.usuario_id = u.id AND ped.eliminado = FALSE
WHERE  u.eliminado = FALSE
GROUP  BY u.id, u.nombre, u.apellido)
EXCEPT
(WITH gasto_por_usuario AS (
    SELECT u.id,
           u.nombre || ' ' || u.apellido AS nombre_completo,
           SUM(ped.total) AS gasto
    FROM   usuario u
    JOIN   pedido ped ON ped.usuario_id = u.id AND ped.eliminado = FALSE
    WHERE  u.eliminado = FALSE
    GROUP  BY u.id, u.nombre, u.apellido
)
SELECT id, nombre_completo, gasto,
       RANK() OVER (ORDER BY gasto DESC) AS puesto
FROM   gasto_por_usuario);

-- ---------------------------------------------------------------------
-- (a) Ranking: A2 EXCEPT A1 (debe dar 0 filas)
-- ---------------------------------------------------------------------
(WITH gasto_por_usuario AS (
    SELECT u.id,
           u.nombre || ' ' || u.apellido AS nombre_completo,
           SUM(ped.total) AS gasto
    FROM   usuario u
    JOIN   pedido ped ON ped.usuario_id = u.id AND ped.eliminado = FALSE
    WHERE  u.eliminado = FALSE
    GROUP  BY u.id, u.nombre, u.apellido
)
SELECT id, nombre_completo, gasto,
       RANK() OVER (ORDER BY gasto DESC) AS puesto
FROM   gasto_por_usuario)
EXCEPT
(SELECT u.id,
       u.nombre || ' ' || u.apellido AS nombre_completo,
       SUM(ped.total) AS gasto,
       RANK() OVER (ORDER BY SUM(ped.total) DESC) AS puesto
FROM   usuario u
JOIN   pedido ped ON ped.usuario_id = u.id AND ped.eliminado = FALSE
WHERE  u.eliminado = FALSE
GROUP  BY u.id, u.nombre, u.apellido);

-- ---------------------------------------------------------------------
-- (b) Subconsulta: B1 EXCEPT B2 (debe dar 0 filas)
-- ---------------------------------------------------------------------
(SELECT p.id, p.nombre, p.precio, p.categoria_id
FROM   producto p
WHERE  p.eliminado = FALSE
  AND  p.precio > (SELECT AVG(p2.precio)
                   FROM   producto p2
                   WHERE  p2.categoria_id = p.categoria_id
                     AND  p2.eliminado = FALSE))
EXCEPT
(WITH promedio_categoria AS (
    SELECT categoria_id, AVG(precio) AS precio_promedio
    FROM   producto
    WHERE  eliminado = FALSE
    GROUP  BY categoria_id
)
SELECT p.id, p.nombre, p.precio, p.categoria_id
FROM   producto p
JOIN   promedio_categoria m ON m.categoria_id = p.categoria_id
WHERE  p.eliminado = FALSE
  AND  p.precio > m.precio_promedio);

-- ---------------------------------------------------------------------
-- (b) Subconsulta: B2 EXCEPT B1 (debe dar 0 filas)
-- ---------------------------------------------------------------------
(WITH promedio_categoria AS (
    SELECT categoria_id, AVG(precio) AS precio_promedio
    FROM   producto
    WHERE  eliminado = FALSE
    GROUP  BY categoria_id
)
SELECT p.id, p.nombre, p.precio, p.categoria_id
FROM   producto p
JOIN   promedio_categoria m ON m.categoria_id = p.categoria_id
WHERE  p.eliminado = FALSE
  AND  p.precio > m.precio_promedio)
EXCEPT
(SELECT p.id, p.nombre, p.precio, p.categoria_id
FROM   producto p
WHERE  p.eliminado = FALSE
  AND  p.precio > (SELECT AVG(p2.precio)
                   FROM   producto p2
                   WHERE  p2.categoria_id = p.categoria_id
                     AND  p2.eliminado = FALSE));

-- ---------------------------------------------------------------------
-- Conteos de control (A1 vs A2, B1 vs B2 deben coincidir)
-- ---------------------------------------------------------------------
-- SELECT COUNT(*) FROM (<A1>) AS a1;  -- comparar con A2
-- SELECT COUNT(*) FROM (<B1>) AS b1;  -- comparar con B2
