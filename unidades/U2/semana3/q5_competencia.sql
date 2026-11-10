-- =====================================================================
-- Food Store — q5_competencia.sql (TP Semana 3, Parte 5)
-- Consulta lenta fijada por la cátedra + estrategias de optimización.
-- Corre SOLO contra copia_trabajo con carga masiva aplicada.
--
-- RESULTADO MEDIDO 2026-09-07 (ver informe_semana3.md §5 y planes/):
--   E0 testigo: 15.272 ms | E1: ~10.2 ms (GANADORA, ~1.5x, conservada)
--   E2 covering: ignorada por el planner (DESCARTADA con DROP INDEX).
-- =====================================================================

-- ---------------------------------------------------------------------
-- 0. La consulta literal de la cátedra FALLA en el esquema actual:
--    columna "activo" no existe (producto tiene disponible + eliminado).
--    Demostración del error (no interrumpe el script):
-- ---------------------------------------------------------------------
-- SELECT id, nombre, precio, stock FROM producto
-- WHERE categoria_id = 1 AND activo = TRUE
--   AND precio BETWEEN 1000 AND 3000 ORDER BY precio DESC;
-- ERROR: no existe la columna «activo»

-- ---------------------------------------------------------------------
-- Q5-corregida (base de la competencia). Mapeo defendido en informe:
--   activo = TRUE  ≡  disponible = TRUE AND eliminado = FALSE
-- ---------------------------------------------------------------------
-- \timing on
EXPLAIN (ANALYZE, BUFFERS, TIMING)
SELECT id, nombre, precio, stock
FROM producto
WHERE categoria_id = 1
  AND disponible = TRUE AND eliminado = FALSE
  AND precio BETWEEN 1000 AND 3000
ORDER BY precio DESC;
-- Guardar salida en planes/q5_antes.txt (plan E0 testigo).

-- ---------------------------------------------------------------------
-- E1 — Índice compuesto parcial (estrategia recomendada)
-- Ataca: Filter (Rows Removed) + Sort. El índice entrega filas ya
-- filtradas por categoria_id y ordenadas por precio DESC; el WHERE parcial
-- lo hace chico (solo vigentes/disponibles, 99% de lecturas).
-- ---------------------------------------------------------------------
CREATE INDEX IF NOT EXISTS ix_prod_cat_precio_vig
    ON producto (categoria_id, precio DESC)
    WHERE disponible = TRUE AND eliminado = FALSE;

ANALYZE producto;

EXPLAIN (ANALYZE, BUFFERS, TIMING)
SELECT id, nombre, precio, stock
FROM producto
WHERE categoria_id = 1
  AND disponible = TRUE AND eliminado = FALSE
  AND precio BETWEEN 1000 AND 3000
ORDER BY precio DESC;
-- Guardar en planes/q5_E1.txt. Esperado: Index Scan usando
-- ix_prod_cat_precio_vig, sin nodo Sort (o Sort evitado), menor
-- Execution Time y menor Buffers (shared hits).

-- ---------------------------------------------------------------------
-- E2 — Variante covering (solo si E1 no logra Index-Only Scan)
-- Agrega INCLUDE (nombre, stock) para que el índice cubra el SELECT y
-- evite visitas al heap. Más grande en disco y más costo de escritura:
-- se acepta solo si el tiempo real baja respecto de E1.
-- ---------------------------------------------------------------------
-- DROP INDEX IF EXISTS ix_prod_cat_precio_vig;  -- aislar E2 antes de crear
-- CREATE INDEX IF NOT EXISTS ix_prod_cat_precio_cov
--     ON producto (categoria_id, precio DESC) INCLUDE (nombre, stock)
--     WHERE disponible = TRUE AND eliminado = FALSE;
-- ANALYZE producto;
-- EXPLAIN (ANALYZE, BUFFERS, TIMING)
-- SELECT id, nombre, precio, stock
-- FROM producto
-- WHERE categoria_id = 1
--   AND disponible = TRUE AND eliminado = FALSE
--   AND precio BETWEEN 1000 AND 3000
-- ORDER BY precio DESC;
-- Guardar en planes/q5_E2.txt. Esperado: Index-Only Scan, Heap Fetches: 0.

-- ---------------------------------------------------------------------
-- Descartada documentada — índice solo en precio (la IA suele proponerla)
-- No filtra por categoría ni evita el Sort; el optimizador la ignora o la
-- usa con Bitmap + Sort igual de lento. Se deja comentada como evidencia
-- de propuesta rechazada con justificación (criterio de aceptación).
-- ---------------------------------------------------------------------
-- CREATE INDEX IF NOT EXISTS ix_prod_precio_solo ON producto (precio);
-- (medir, constatar que no mejora, DROP INDEX, documentar en informe §5)

-- Limpieza para repetir mediciones aisladas:
-- DROP INDEX IF EXISTS ix_prod_cat_precio_vig;
-- DROP INDEX IF EXISTS ix_prod_cat_precio_cov;
-- DROP INDEX IF EXISTS ix_prod_precio_solo;
