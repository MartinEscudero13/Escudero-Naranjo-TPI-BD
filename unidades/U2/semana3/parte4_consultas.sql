-- =====================================================================
-- Food Store — parte4_consultas.sql (TP Semana 3, Parte 4)
-- 2 specs precisas: 1 resumen (agregación) + 1 con subconsulta.
-- Cada spec fija: tablas, filtro borrado lógico, columnas, orden y corte.
-- Verificación de equivalencia con doble EXCEPT (ambos deben dar 0 filas).
-- =====================================================================

-- ---------------------------------------------------------------------
-- SPEC 1 (resumen): para cada categoría vigente (eliminado=FALSE), su
-- nombre y la cantidad de productos vigentes que tiene, incluyendo las
-- categorías sin productos vigentes con cantidad 0. Orden mayor a menor
-- cantidad. Sin SELECT *.
-- ---------------------------------------------------------------------

-- Versión IA (JOIN + GROUP BY, generada desde la spec):
-- consulta_A1
SELECT c.nombre AS categoria, COUNT(p.id) AS cantidad
FROM categoria c
LEFT JOIN producto p
  ON p.categoria_id = c.id AND p.eliminado = FALSE
WHERE c.eliminado = FALSE
GROUP BY c.id, c.nombre
ORDER BY cantidad DESC;

-- Versión propia alternativa (subconsulta escalar correlacionada):
-- consulta_B1
SELECT c.nombre AS categoria,
       (SELECT COUNT(*) FROM producto p
        WHERE p.categoria_id = c.id AND p.eliminado = FALSE) AS cantidad
FROM categoria c
WHERE c.eliminado = FALSE
ORDER BY cantidad DESC;

-- Verificación de equivalencia (ambas deben devolver 0 filas):
-- (SELECT c.nombre AS categoria, COUNT(p.id) AS cantidad
--  FROM categoria c LEFT JOIN producto p
--    ON p.categoria_id = c.id AND p.eliminado = FALSE
--  WHERE c.eliminado = FALSE GROUP BY c.id, c.nombre)
-- EXCEPT
-- (SELECT c.nombre AS categoria,
--         (SELECT COUNT(*) FROM producto p
--          WHERE p.categoria_id = c.id AND p.eliminado = FALSE) AS cantidad
--  FROM categoria c WHERE c.eliminado = FALSE);
-- y al revés (B1 EXCEPT A1). Pegar ambas salidas en el informe §4.

-- ---------------------------------------------------------------------
-- SPEC 2 (subconsulta): pedidos vigentes cuyo total supera el promedio
-- general de pedidos vigentes. Columnas: id, total. Orden total DESC.
-- Tablas: solo pedido. Filtro: eliminado=FALSE en consulta y subconsulta.
-- Corte: sin LIMIT ni HAVING (todos los que superen el promedio).
-- ---------------------------------------------------------------------

-- Versión IA (subconsulta no correlacionada, = analítica D de queries.sql):
-- consulta_A2
SELECT id, total
FROM pedido
WHERE eliminado = FALSE
  AND total > (SELECT AVG(total) FROM pedido WHERE eliminado = FALSE)
ORDER BY total DESC;

-- Versión propia alternativa (CTE + JOIN contra promedio materializado):
-- consulta_B2
WITH promedio AS (
    SELECT AVG(total) AS valor FROM pedido WHERE eliminado = FALSE
)
SELECT p.id, p.total
FROM pedido p
CROSS JOIN promedio m
WHERE p.eliminado = FALSE AND p.total > m.valor
ORDER BY p.total DESC;

-- Verificación de equivalencia (ambas 0 filas):
-- (SELECT id, total FROM pedido WHERE eliminado = FALSE
--   AND total > (SELECT AVG(total) FROM pedido WHERE eliminado = FALSE))
-- EXCEPT
-- (WITH promedio AS (SELECT AVG(total) AS valor FROM pedido WHERE eliminado = FALSE)
--  SELECT p.id, p.total FROM pedido p CROSS JOIN promedio m
--  WHERE p.eliminado = FALSE AND p.total > m.valor);
-- y al revés (B2 EXCEPT A2).
