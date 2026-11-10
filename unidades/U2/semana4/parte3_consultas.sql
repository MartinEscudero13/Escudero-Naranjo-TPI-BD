-- =====================================================================
-- Martin Escudero y Lautaro Naranjo
-- Food Store — unidades/U2/semana4/parte3_consultas.sql (TP Semana 4, Parte 3)
-- 2 specs precisas: (a) ranking con ventana + (b) subconsulta correlacionada.
-- Cada spec fija: tablas, filtro eliminado=FALSE en CADA tabla, columnas,
-- partición/orden y desempate. Sin SELECT *. Verificación con doble EXCEPT.
-- Corre contra copia_trabajo (o foodstore: son consultas de solo lectura).
-- =====================================================================

-- ---------------------------------------------------------------------
-- SPEC (a) — Ranking con función de ventana
-- "Para cada usuario vigente (usuario.eliminado=FALSE) con al menos un
-- pedido vigente (pedido.eliminado=FALSE), su id, su nombre completo
-- (nombre || ' ' || apellido), el gasto total (SUM de pedido.total),
-- y su puesto RANK() de mayor a menor gasto (empates comparten puesto).
-- Desempate de orden final: puesto ASC, u.id ASC. Sin SELECT *."
-- Tablas: usuario + pedido. Filtros: ambos eliminado=FALSE.
-- Columnas: id, nombre_completo, gasto, puesto.
-- ---------------------------------------------------------------------

-- Versión A1 (JOIN + GROUP BY + ventana, generada desde la spec):
SELECT u.id,
       u.nombre || ' ' || u.apellido AS nombre_completo,
       SUM(ped.total) AS gasto,
       RANK() OVER (ORDER BY SUM(ped.total) DESC) AS puesto
FROM   usuario u
JOIN   pedido ped ON ped.usuario_id = u.id AND ped.eliminado = FALSE
WHERE  u.eliminado = FALSE
GROUP  BY u.id, u.nombre, u.apellido
ORDER  BY puesto ASC, u.id ASC;

-- Versión A2 (CTE con agregación + ventana por fuera, misma spec):
WITH gasto_por_usuario AS (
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
FROM   gasto_por_usuario
ORDER  BY puesto ASC, id ASC;

-- Verificación de equivalencia (ambas deben devolver 0 filas):
-- (SELECT ... A1 ...) EXCEPT (SELECT ... A2 ...);
-- (SELECT ... A2 ...) EXCEPT (SELECT ... A1 ...);
-- NOTA: A1 y A2 devuelven el mismo conjunto (mismas columnas y orden).
-- Comparar además COUNT(*) y una muestra de filas, igual que Semana 3.

-- ---------------------------------------------------------------------
-- SPEC (b) — Subconsulta correlacionada
-- "Productos vigentes (producto.eliminado=FALSE) cuyo precio sea mayor
-- que el promedio de precios de los productos vigentes de su misma
-- categoría (categoria_id). Columnas: id, nombre, precio, categoria_id.
-- Filtro eliminado=FALSE en consulta y subconsulta. Orden: precio DESC,
-- desempate id ASC. Sin SELECT *."
-- Tablas: solo producto (auto-referencia correlacionada por categoria_id).
-- ---------------------------------------------------------------------

-- Versión B1 (subconsulta correlacionada, = spec literal):
SELECT p.id, p.nombre, p.precio, p.categoria_id
FROM   producto p
WHERE  p.eliminado = FALSE
  AND  p.precio > (SELECT AVG(p2.precio)
                   FROM   producto p2
                   WHERE  p2.categoria_id = p.categoria_id
                     AND  p2.eliminado = FALSE)
ORDER  BY p.precio DESC, p.id ASC;

-- Versión B2 (JOIN contra promedio por categoría, misma spec):
WITH promedio_categoria AS (
    SELECT categoria_id, AVG(precio) AS precio_promedio
    FROM   producto
    WHERE  eliminado = FALSE
    GROUP  BY categoria_id
)
SELECT p.id, p.nombre, p.precio, p.categoria_id
FROM   producto p
JOIN   promedio_categoria m ON m.categoria_id = p.categoria_id
WHERE  p.eliminado = FALSE
  AND  p.precio > m.precio_promedio
ORDER  BY p.precio DESC, p.id ASC;

-- Verificación de equivalencia (ambas 0 filas):
-- (SELECT ... B1 ...) EXCEPT (SELECT ... B2 ...);
-- (SELECT ... B2 ...) EXCEPT (SELECT ... B1 ...);
