# spec: indice_pedido_fecha_estado
**Objetivo:** acelerar el reporte "pedidos confirmados de un mes" (uso diario en caja/administración).
**Consulta afectada:**
  SELECT id, fecha, total FROM pedido
  WHERE fecha BETWEEN :desde AND :hasta
    AND estado = 'CONFIRMADO' AND eliminado = FALSE;
**Columnas candidatas:** fecha (alta selectividad, rango), estado (baja selectividad, igualdad).
**Frecuencia:** alta (reporte mensual + consultas por rango de fechas).
**Criterio de aceptación:** el plan pasa de Seq Scan a Index Scan / Bitmap Heap Scan
sobre pedido y el tiempo baja al menos un orden de magnitud en copia_trabajo
(200k pedidos). Índice propuesto: compuesto parcial (fecha, estado)
WHERE eliminado = FALSE.
