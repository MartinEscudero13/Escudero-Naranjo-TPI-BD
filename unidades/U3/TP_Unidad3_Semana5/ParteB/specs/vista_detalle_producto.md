# spec: vista_detalle_producto
**Objetivo:** reporte "detalle de un pedido con el nombre del producto".
**Columnas a exponer:** id, pedido_id, producto_id, producto (nombre), cantidad,
precio_unitario, subtotal.
**Filtro de vigencia:** dp.eliminado = FALSE (el producto puede estar dado de baja:
el detalle histórico conserva producto_id y nombre al momento de la venta; el
JOIN es INNER porque todo detalle referencia un producto existente).
**Seguridad:** no expone columnas sensibles.
**Criterio de aceptación:** doble EXCEPT contra la consulta manual con 0 filas.
