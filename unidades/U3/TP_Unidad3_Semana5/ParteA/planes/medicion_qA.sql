-- Medición Q-A: reporte mensual confirmados (antes/después de ParteA/indices.sql).
-- psql -d copia_trabajo -f ParteA/planes/medicion_qA.sql > ParteA/planes/qA_antes.txt
EXPLAIN (ANALYZE, BUFFERS, TIMING)
SELECT id, fecha, total FROM pedido
WHERE fecha BETWEEN CURRENT_DATE - 30 AND CURRENT_DATE
  AND estado = 'CONFIRMADO' AND eliminado = FALSE;
