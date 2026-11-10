# spec DESCARTADA: indice_pedido_solo_estado
**Objetivo evaluado:** filtrar por estado sin otra condición
(WHERE estado = 'PENDIENTE' AND eliminado = FALSE).
**Motivo del descarte (sobreindexación):** estado_pedido tiene solo 4 valores
(baja cardinalidad); el índice solo en estado no es selectivo, no ordena,
no cubre JOIN ni ORDER BY, y duplica mantenimiento en cada INSERT/UPDATE
de pedido sin cambiar el plan frente al compuesto (fecha, estado) ya aceptado.
**Decisión:** DESCARTADA. Se documenta con medición testigo (el planner la ignora
o el tiempo no mejora) y no entra en indices.sql.
