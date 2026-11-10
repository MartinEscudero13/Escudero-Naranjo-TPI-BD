# spec: indice_detalle_producto
**Objetivo:** acelerar las búsquedas selectivas por producto en detalle_pedido
(detalle por producto, productos sin ventas, JOIN dp -> producto de las
analíticas A/B) y calzar exacto con el filtro de vigencia.
**Consulta afectada:**
  SELECT * FROM detalle_pedido WHERE producto_id = :pid AND eliminado = FALSE;
  -- contexto agregado (no se espera mejora; se mide y documenta de todos modos):
  -- top 5 vendidos y facturación por categoría y mes (analíticas A/B).
**Columnas candidatas:** detalle_pedido.producto_id (existe ix_detalle_producto_id
completo, sin filtro de vigencia; el 99% de las lecturas filtra eliminado = FALSE).
**Frecuencia:** alta (cada reporte agregado y cada consulta por producto recorre detalle).
**Criterio de aceptación:** en búsquedas selectivas el plan elimina el Filter
(vigencia absorbida por el índice parcial). En la agregación total (400k filas)
se acepta que el plan no cambie (Seq + Hash sigue ganando al leer el 100%).
**Índice propuesto:** (producto_id) WHERE eliminado = FALSE.
**NOTA de diseño:** se evaluó primero (pedido_id) y se descartó por redundante con
UNIQUE(pedido_id, producto_id), cuyo índice implícito ya cubre esa dirección
(medido en vivo: Bitmap Index Scan sobre la restricción UNIQUE).
