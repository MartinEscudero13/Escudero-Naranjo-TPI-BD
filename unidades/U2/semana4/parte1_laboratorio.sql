-- =====================================================================
-- Martin Escudero y Lautaro Naranjo
-- Food Store — unidades/U2/semana4/parte1_laboratorio.sql (TP Semana 4, Parte 1)
-- 2 consultas analíticas de queries.sql sobre base masiva:
--   QB = analítica B (facturación por categoría y mes, 4 tablas)
--   QC = analítica C (ranking de usuarios por gasto, 2 tablas)
-- Corre SOLO contra copia_trabajo con carga masiva + índices Semana 3.
-- Flujo por consulta: EXPLAIN antes → CREATE INDEX → ANALYZE → EXPLAIN.
-- Guarda cada salida en unidades/U2/semana4/planes/q4_<q>_antes|despues.txt
--
-- RESULTADO MEDIDO (ver informe_semana4.docx §1 y planes/):
--   QB: 353.702 → 291.584 ms (solo caché caliente, DESCARTADOS).
--   QC: 183.549 → 174.672 ms (ruido de medición, DESCARTADO).
-- Estado final: sin índices q4 (los 3 eliminados con DROP INDEX).
-- =====================================================================

-- ---------------------------------------------------------------------
-- 0. Guarda de seguridad: abortar si no estamos en copia_trabajo
-- ---------------------------------------------------------------------
DO $$
BEGIN
    IF current_database() <> 'copia_trabajo' THEN
        RAISE EXCEPTION 'Bloqueo de seguridad: este script solo corre en copia_trabajo (actual: %)', current_database();
    END IF;
END $$;

-- ---------------------------------------------------------------------
-- QB — Analítica B literal de queries.sql: facturación por categoría y mes
-- Tablas: detalle_pedido + pedido + producto + categoria (3 JOINs).
-- ---------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS, TIMING)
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
-- Guardar salida en unidades/U2/semana4/planes/q4_b_antes.txt
-- Identificar: algoritmos de join (Hash Join / Nested Loop / Merge Join)
-- por cada combinación + Seq Scan vs Index Scan + Sort/HashAggregate.

-- ---------------------------------------------------------------------
-- QC — Analítica C literal de queries.sql: ranking de usuarios por gasto
-- Tablas: pedido + usuario (1 JOIN) + ventana RANK().
-- ---------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS, TIMING)
SELECT u.id, u.nombre || ' ' || u.apellido AS usuario,
       SUM(ped.total) AS gasto,
       RANK() OVER (ORDER BY SUM(ped.total) DESC) AS puesto
FROM   pedido ped
JOIN   usuario u ON u.id = ped.usuario_id
WHERE  ped.eliminado = FALSE
GROUP  BY u.id, u.nombre, u.apellido
ORDER  BY puesto;
-- Guardar salida en unidades/U2/semana4/planes/q4_c_antes.txt

-- ---------------------------------------------------------------------
-- Índices propuestos por la IA a partir de los planes reales "antes"
-- (justificación por nodo de join concreto en informe_semana4.docx §1).
-- RESULTADO MEDIDO (ver planes/q4_*_despues.txt): los 3 fueron ignorados
-- por el planner (planes idénticos, mismos cost); QB 353.702 → 291.584 ms
-- solo por caché caliente, QC 183.549 → 174.672 ms ruido. Se descartaron
-- con DROP INDEX: en agregaciones totales Seq + Hash sigue ganando
-- (igual que Semana 3 Q2/Q3/QB; gana el tiempo real, no el cost).
-- ---------------------------------------------------------------------
-- Candidato QB-1 (JOIN detalle→producto + filtro vigente) — DESCARTADO:
-- CREATE INDEX ix_q4_detalle_prod_vig
--     ON detalle_pedido (producto_id) WHERE eliminado = FALSE;
-- Candidato QB-2 (JOIN detalle→pedido + filtro vigente) — DESCARTADO:
-- CREATE INDEX ix_q4_detalle_pedido_vig
--     ON detalle_pedido (pedido_id) WHERE eliminado = FALSE;
-- Candidato QC-1 (JOIN pedido→usuario + filtro vigente) — DESCARTADO:
-- CREATE INDEX ix_q4_pedido_usuario_vig
--     ON pedido (usuario_id) WHERE eliminado = FALSE;
-- Tras cada CREATE se ejecutó ANALYZE <tabla> y se re-midió con el mismo
-- EXPLAIN (salidas en planes/q4_b_despues.txt y q4_c_despues.txt).
-- Limpieza aplicada: DROP INDEX ix_q4_detalle_prod_vig,
-- ix_q4_detalle_pedido_vig, ix_q4_pedido_usuario_vig.
