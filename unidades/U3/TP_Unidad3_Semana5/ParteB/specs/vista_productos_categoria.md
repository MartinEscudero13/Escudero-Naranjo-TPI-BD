# spec: vista_productos_categoria
**Objetivo:** reporte "productos vigentes con su categoría" (catálogo del sistema).
**Columnas a exponer:** id, nombre, precio, stock, disponible, categoria_id, categoria (nombre).
**Filtro de vigencia:** p.eliminado = FALSE AND c.eliminado = FALSE.
**Seguridad:** no expone columnas sensibles (producto no tiene).
**Criterio de aceptación:** SELECT * FROM v_productos_vigentes devuelve exactamente
las mismas filas que la consulta manual (doble EXCEPT con 0 filas).
