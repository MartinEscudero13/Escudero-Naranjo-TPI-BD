-- =====================================================================
-- Escudero / Naranjo — Food Store — TP Unidad 3 Semana 5, Parte A — indices.sql
-- Plan de indexado asistido por IA. Solo contra copia_trabajo.
-- Specs fuente: specs/indice_*.md. No modifica tablas ni restricciones.
-- Medido 2026-09-17 en copia_trabajo (200008 pedidos / 400012 detalles).
-- Q-A 42.533 -> 4.342 ms (~10x) | Q-C usa el parcial (58% más chico) |
-- Q-B y Q-D agregadas sin cambio de plan (se documentan igual).
-- =====================================================================

-- I1 — Reporte mensual "pedidos confirmados de un mes".
-- Ataca: SELECT ... FROM pedido WHERE fecha BETWEEN ... AND estado = 'CONFIRMADO'
--   AND eliminado = FALSE. Compuesto (fecha rango + estado igualdad),
--   parcial vigente (99% de lecturas). Fecha primera por alta selectividad.
-- Medición: Parallel Seq Scan (42.533 ms) -> Bitmap Heap Scan con
--   ix_pedido_fecha_estado_vig (4.342 ms, ~10x). Ver planes/qA_antes|despues.txt.
CREATE INDEX IF NOT EXISTS ix_pedido_fecha_estado_vig
    ON pedido (fecha, estado) WHERE eliminado = FALSE;

-- I2 — Búsquedas selectivas por producto en detalle_pedido + analíticas A/B.
-- Ataca: WHERE producto_id = X AND eliminado = FALSE (detalle de producto,
--   productos sin ventas, top vendidos) y el JOIN dp -> producto.
--   schema.sql trae ix_detalle_producto_id completo; este parcial calza exacto
--   con el predicado de vigencia y elimina el Filter del plan.
-- Medición selectiva: Index Scan con Filter (0.209 ms) -> Index Scan sin
--   Filter con ix_detalle_producto_vig (0.126 ms). Las agregaciones totales
--   Q-B (330.904 -> 322.528 ms) y Q-D (179.965 -> 173.747 ms) mantienen
--   Seq Scan + Hash (ruido): se acepta por la mejora selectiva, no por la
--   agregación. Ver planes/qB_*.txt y qD_*.txt.
-- NOTA: se evaluó primero un índice en detalle_pedido(pedido_id) y se
--   descartó por redundante con UNIQUE(pedido_id, producto_id), cuyo índice
--   implícito ya cubre esa dirección (ver ../duia.md, Parte A).
CREATE INDEX IF NOT EXISTS ix_detalle_producto_vig
    ON detalle_pedido (producto_id) WHERE eliminado = FALSE;

-- I3 — Historial por usuario (HU-PED-01 / v_pedidos_resumen WHERE usuario_id).
-- Ataca: filtro por usuario_id + vigencia. El índice completo
--   ix_pedido_usuario_id ya existe; este parcial (1824 kB vs 4400 kB) calza
--   exacto con el predicado eliminado = FALSE del 99% de las lecturas.
-- Medición: Bitmap con ix_pedido_usuario_id + Filter (0.227 ms) -> Bitmap
--   con ix_pedido_usuario_vig, vigencia en el Recheck Cond (0.224 ms).
--   Sin mejora de tiempo; se acepta por tamaño (58% más chico) y calce exacto:
--   el planner prefiere el parcial. Ver planes/qC_antes|despues.txt.
CREATE INDEX IF NOT EXISTS ix_pedido_usuario_vig
    ON pedido (usuario_id) WHERE eliminado = FALSE;

-- Descartado (NO crear): índice solo en pedido(estado). Baja cardinalidad
-- (4 valores), redundante con I1. Probado en vivo: con el índice creado el
-- planner lo ignoró y siguió usando ix_pedido_fecha_estado_vig para Q-A.
-- Se eliminó con DROP INDEX. Ver specs/indice_descartado_solo_estado.md
-- e ../informe_mediciones.md (Parte A, §5).
-- CREATE INDEX ix_pedido_solo_estado ON pedido (estado);

-- Estadísticas para el optimizador tras crear los índices:
ANALYZE pedido;
ANALYZE detalle_pedido;
