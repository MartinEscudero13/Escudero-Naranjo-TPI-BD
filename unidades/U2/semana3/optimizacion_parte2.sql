-- =====================================================================
-- Food Store — optimizacion_parte2.sql (TP Semana 3, Parte 2)
-- 3 consultas lentas de queries.sql + 1 bonus (QB) con planes antes/después.
-- Corre SOLO contra copia_trabajo con carga masiva aplicada.
-- Flujo por consulta: EXPLAIN antes → CREATE INDEX → ANALYZE → EXPLAIN.
--
-- RESULTADO MEDIDO 2026-09-07 (ver informe_semana3.md §2 y planes/):
--   Q1: 13.221 → 11.071 ms (1.2x, ACEPTADO, índice conservado).
--   Q2: 0.323 → 0.653 ms (sin mejora, DESCARTADO con DROP INDEX).
--   Q3: 367.893 → 296.487 ms con plan idéntico (caché, no índice; DESCARTADO).
--   QB: 620.769 → 715.709 ms (sin mejora documentada).
-- Estado final: solo ix_q1_prod_cat_precio conservado (+ E1 de Parte 5).
-- =====================================================================

-- ---------------------------------------------------------------------
-- Q1 — HU-PROD-01: productos por categoría con filtro de precio y orden
-- (misma familia que Q5, pero con JOIN a categoría como en queries.sql)
-- ---------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS, TIMING)
SELECT p.id, p.nombre, p.precio, p.stock, c.nombre AS categoria
FROM producto p
JOIN categoria c ON c.id = p.categoria_id
WHERE p.categoria_id = 2 AND p.eliminado = FALSE
  AND p.precio BETWEEN 1000 AND 3000
ORDER BY p.precio DESC;
-- planes/q1_antes.txt

-- Índice Q1 (compuesto parcial, evita Filter + Sort):
CREATE INDEX IF NOT EXISTS ix_q1_prod_cat_precio
    ON producto (categoria_id, precio DESC)
    WHERE eliminado = FALSE;
ANALYZE producto;

EXPLAIN (ANALYZE, BUFFERS, TIMING)
SELECT p.id, p.nombre, p.precio, p.stock, c.nombre AS categoria
FROM producto p
JOIN categoria c ON c.id = p.categoria_id
WHERE p.categoria_id = 2 AND p.eliminado = FALSE
  AND p.precio BETWEEN 1000 AND 3000
ORDER BY p.precio DESC;
-- planes/q1_despues.txt

-- ---------------------------------------------------------------------
-- Q2 — HU-PED-01: historial de pedidos por usuario (vista resumen)
-- Sin índice parcial vigente, filtra 200k pedidos con Seq Scan.
-- ---------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS, TIMING)
SELECT id, usuario, fecha, estado, forma_pago, total
FROM v_pedidos_resumen
WHERE usuario_id = 42
ORDER BY id;
-- planes/q2_antes.txt

-- Índice Q2: el existente ix_pedido_usuario_id(usuario_id) no filtra
-- eliminado; el parcial lo reemplaza en la práctica para vigentes:
CREATE INDEX IF NOT EXISTS ix_q2_pedido_usuario_vig
    ON pedido (usuario_id) WHERE eliminado = FALSE;
ANALYZE pedido;

EXPLAIN (ANALYZE, BUFFERS, TIMING)
SELECT id, usuario, fecha, estado, forma_pago, total
FROM v_pedidos_resumen
WHERE usuario_id = 42
ORDER BY id;
-- planes/q2_despues.txt (esperado: Index Scan en pedido + Nested Loop a usuario)

-- ---------------------------------------------------------------------
-- Q3 — Analítica A: top 5 productos más vendidos (agregación masiva)
-- GROUP BY sobre ~400k detalles + JOIN a producto.
-- ---------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS, TIMING)
SELECT pr.id, pr.nombre, SUM(dp.cantidad) AS unidades
FROM detalle_pedido dp
JOIN producto pr ON pr.id = dp.producto_id
WHERE dp.eliminado = FALSE
GROUP BY pr.id, pr.nombre
ORDER BY unidades DESC
LIMIT 5;
-- planes/q3_antes.txt

-- Índice Q3: cubrir el JOIN + filtro para evitar Seq Scan en detalle:
CREATE INDEX IF NOT EXISTS ix_q3_detalle_prod_vig
    ON detalle_pedido (producto_id) WHERE eliminado = FALSE;
ANALYZE detalle_pedido;

EXPLAIN (ANALYZE, BUFFERS, TIMING)
SELECT pr.id, pr.nombre, SUM(dp.cantidad) AS unidades
FROM detalle_pedido dp
JOIN producto pr ON pr.id = dp.producto_id
WHERE dp.eliminado = FALSE
GROUP BY pr.id, pr.nombre
ORDER BY unidades DESC
LIMIT 5;
-- planes/q3_despues.txt
-- NOTA honesta para el informe: en agregaciones que tocan el 100% de la
-- tabla el índice puede NO mejorar (Seq + HashAggregate sigue ganando).
-- Si no mejora, se documenta igual (qué se esperaba, qué pasó, por qué).
