# spec: vista_pedidos_usuario (SEGURIDAD)
**Objetivo:** reporte "pedidos con los datos del usuario" sin exponer credenciales.
**Columnas a exponer:** id, usuario_id, usuario (nombre + apellido), fecha, estado,
forma_pago, total.
**Filtro de vigencia:** ped.eliminado = FALSE (se muestra el usuario aunque esté
dado de baja: el historial no se borra; solo se oculta la contraseña).
**Columna a OCULTAR por seguridad:** usuario.contrasena (y no se expone mail ni
celular: solo nombre + apellido). Permite GRANT SELECT sobre la vista sin dar
acceso a la tabla base usuario.
**Criterio de aceptación:** la vista no contiene ninguna columna llamada contrasena
(verificado en information_schema.columns) y su contenido coincide con la
consulta manual (doble EXCEPT con 0 filas).
