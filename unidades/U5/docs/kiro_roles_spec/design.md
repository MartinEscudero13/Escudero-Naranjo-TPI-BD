# Diseño de permisos — Food Store (Kiro: design)
**Base:** `foodstore_u5`. Tablas: `categoria, producto, usuario, pedido, detalle_pedido` + vistas `v_*`.

## Matriz de privilegios
| Rol | CONNECT/USAGE | SELECT | INSERT | UPDATE | DELETE | DDL | Columna `usuario` |
|---|---|---|---|---|---|---|---|
| rol_app_lectura | CONNECT+USAGE public | categoria, producto, pedido, detalle_pedido, usuario(*) + vistas | — | — | — | — | solo `id,nombre,apellido,mail,rol,eliminado,created_at` |
| rol_app_escritura | CONNECT+USAGE | todas (para operar) | pedido, detalle_pedido | producto(stock), pedido(estado) | — | — | sin `contrasena/celular`; `EXECUTE sp_crear_pedido` |
| rol_soporte | CONNECT+USAGE | todas + vistas | — | usuario(nombre,apellido,mail,celular,eliminado), pedido(estado,eliminado), producto(nombre,descripcion,precio,stock,disponible,imagen,categoria_id,eliminado), categoria(nombre,descripcion,eliminado) | — | — | `SELECT` sin `contrasena`; `UPDATE` sin `contrasena` ni `rol` |
| rol_reportes | CONNECT+USAGE | todas + vistas | — | — | — | — | solo columnas no secretas |
| rol_auditor | CONNECT+USAGE | todas + vistas | — | — | — | — | sin `contrasena` |
| app_web | hereda lectura+escritura | — | — | — | — | — | vía herencia |
| admin_datos | CONNECT+USAGE+CREATE | todas + vistas | todas | todas | — (borrado lógico: `UPDATE eliminado`) | CREATE en public (no es owner del esquema) | todas (DML) |
| auditor_ext | hereda auditor | — | — | — | — | — | vía herencia |

(*) Lectura/reportes/soporte/auditor: `GRANT SELECT(col...)` explícito + `REVOKE SELECT(contrasena)` efectivo por no otorgar.
`fn_autenticar(mail,hash)` y `fn_resetear_password` son `SECURITY DEFINER` del owner con `SET search_path = pg_catalog, public` para que `app_web` autentique sin `SELECT` directo sobre `contrasena`. `EXECUTE` de `fn_autenticar` a los roles de app; `fn_resetear_password` solo a `admin_datos`.

**Alta de pedidos:** la vía canónica es `CALL sp_crear_pedido(...)` (definida en `objects.sql` de la base). Es `SECURITY INVOKER`, pero su trigger `fn_recalcular_total` se ejecuta como owner porque en `roles.sql` se lo declara `SECURITY DEFINER SET search_path = pg_catalog, public`; por eso `rol_app_escritura` solo necesita `EXECUTE sp_crear_pedido` y `UPDATE(pedido.estado)`, **no** `UPDATE(pedido.total)`. Así se evita que la app pueda fijar totales a mano y se mantiene el total calculado por el trigger.

## Default privileges (tablas/secuencias futuras en public)
- `ALTER DEFAULT PRIVILEGES ... GRANT SELECT` a lectura/escritura/soporte/reportes/auditor.
- `admin_datos` recibe `SELECT, INSERT, UPDATE` por defecto (sin `DELETE/TRUNCATE`) para tablas creadas por `postgres`; en las que crea él mismo es owner.
- `USAGE, SELECT` por defecto sobre secuencias para escritura y `admin_datos`.
- No se otorgan `INSERT/UPDATE` por defecto a los roles de app: la escritura se concede explícitamente sobre las tablas existentes (`pedido`, `detalle_pedido`, columnas de `producto`/`pedido`), para no ampliar la matriz a tablas futuras sin revisión.
- Revocación base: `REVOKE CREATE ON SCHEMA public FROM PUBLIC` + `REVOKE ALL ON DATABASE foodstore_u5 FROM PUBLIC`.

## Verificación
- `sql/verificacion_permisos.sql` → `docs/verificacion_permisos.txt`: roles y atributos, membresías (`pg_auth_members`), ACL de esquema/base, funciones **y procedimientos** (`fn_%`/`sp_%`), default ACL, grants por tabla/columna para **todos** los roles (incluido `admin_datos`) y matriz `has_column_privilege`/`has_table_privilege`/`has_function_privilege` con `sp_crear_pedido`.
- Alta de pedido como `app_web`: `CALL sp_crear_pedido(1,'EFECTIVO','[{"producto_id":1,"cantidad":1}]'::jsonb)` y alta directa `pedido`+`detalle_pedido`, ambas con `ROLLBACK` → OK.
- El escalamiento `GRANT admin_datos TO app_web` debe fallar (Parte C).
- `rol_soporte` no puede cambiar `pedido.total` ni `usuario.rol`; `admin_datos` no puede `DELETE`/`TRUNCATE` (borrado lógico).
