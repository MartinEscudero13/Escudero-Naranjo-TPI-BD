-- =====================================================================
-- Martin Escudero y Lautaro Naranjo
-- Food Store — unidades/U2/semana4/parte4_competencia.sql (TP Semana 4, Parte 4)
-- Consulta común de la competencia: QB (facturación por categoría y mes),
-- igual para todos los equipos, sobre la base masiva compartida.
-- Gana el mejor tiempo real (EXPLAIN ANALYZE). Se documenta toda propuesta
-- descartada, no solo la ganadora.
-- Corre SOLO contra copia_trabajo.
-- =====================================================================

DO $$
BEGIN
    IF current_database() <> 'copia_trabajo' THEN
        RAISE EXCEPTION 'Bloqueo de seguridad: este script solo corre en copia_trabajo (actual: %)', current_database();
    END IF;
END $$;

-- Consulta común (analítica B literal de queries.sql):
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
-- E0 testigo: guardar en unidades/U2/semana4/planes/q4_comp_antes.txt

-- Resultado medido: E0 testigo 353.702 ms; tras los 3 índices de Parte 1
-- el plan quedó idéntico (solo caché), así que se descartaron con DROP INDEX
-- y gana E0 (sin índice). Detalle en informe_semana4.docx §4 y
-- unidades/U2/semana4/planes/q4_comp_antes.txt.
