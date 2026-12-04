# TP U5 — Roles, auditoría y anonimización (Food Store)

Trabajo práctico de Base de Datos II (Escudero / Naranjo). Este repo **no redefine** el esquema de Food Store: se apoya en la base canónica de `unidades/U1/sql` y agrega la parte de seguridad (roles, `SECURITY DEFINER`, auditoría, simulacro de incidente y anonimización).

## Base de datos

- Nombre de trabajo: `foodstore_u5`.
- Origen: `unidades/U1/sql` con `schema.sql`, `data.sql` y `objects.sql`.
- La base original **no** trae `fn_autenticar` ni `fn_resetear_password`; las reconstruye `sql/roles.sql`.
- La vía canónica de alta de pedidos es `CALL sp_crear_pedido(...)` (definida en `objects.sql`). Es `SECURITY INVOKER`, pero su trigger `fn_recalcular_total` se declara `SECURITY DEFINER SET search_path` en `sql/roles.sql`; por eso `rol_app_escritura` solo necesita `EXECUTE` sobre el procedimiento y `UPDATE(pedido.estado)`, **no** `UPDATE(pedido.total)`. Así la app no puede fijar totales a mano.
- **Orden importante:** `roles.sql` debe ejecutarse **después** de `objects.sql`. Si se recarga `objects.sql`, volver a ejecutar `roles.sql` para reaplicar `SECURITY DEFINER` y los privilegios.

## Prerrequisitos

- PostgreSQL 18 con `psql` en el `PATH`.
- La carpeta `..\U1\sql` (con `schema.sql`, `data.sql`, `objects.sql`) del repo consolidado.
- Un usuario administrador de PostgreSQL (los ejemplos usan `postgres`).

> **Portabilidad:** el repo U5 no duplica el esquema; usa la base canónica de `unidades/U1/sql`. Si se entrega un zip, incluir esa carpeta o copiar los tres scripts base a una carpeta `base\`.

## Puesta en marcha (PowerShell)

```powershell
$env:PGPASSWORD = '<clave-del-postgres-local>'   # clave del superusuario local; ajustar
$base = '..\U1\sql'

# 1. Crear la base (borra si existe; WITH FORCE cierra conexiones)
psql -h localhost -U postgres -d postgres -c "DROP DATABASE IF EXISTS foodstore_u5 WITH (FORCE);"
psql -h localhost -U postgres -d postgres -c "CREATE DATABASE foodstore_u5;"

# 2. Cargar la base en orden
psql -h localhost -U postgres -d foodstore_u5 -v ON_ERROR_STOP=1 -f "$base\schema.sql"
psql -h localhost -U postgres -d foodstore_u5 -v ON_ERROR_STOP=1 -f "$base\data.sql"
psql -h localhost -U postgres -d foodstore_u5 -v ON_ERROR_STOP=1 -f "$base\objects.sql"

# 3. Roles, funciones y privilegios (idempotente: se puede correr 2 veces)
psql -h localhost -U postgres -d foodstore_u5 -v ON_ERROR_STOP=1 -f .\sql\roles.sql
psql -h localhost -U postgres -d foodstore_u5 -v ON_ERROR_STOP=1 -f .\sql\roles.sql

# 4. Tabla anonimizada para la Parte D
psql -h localhost -U postgres -d foodstore_u5 -v ON_ERROR_STOP=1 -f .\sql\usuario_anon.sql
```

`usuario_anon` queda **owner-only**: el script revoca los grants de los roles de aplicación y de `admin_datos`, para que la evidencia de permisos no dependa de los `ALTER DEFAULT PRIVILEGES` y sea determinista entre corridas.

Si se usa otro nombre de base: `psql -d otra_base -v dbname=otra_base -f .\sql\roles.sql`.

## Auditoría (Parte B)

Antes de la prueba, como `postgres`:

```powershell
psql -h localhost -U postgres -d postgres -c "ALTER SYSTEM SET log_connections='on';"
psql -h localhost -U postgres -d postgres -c "ALTER SYSTEM SET log_disconnections='on';"
psql -h localhost -U postgres -d postgres -c "ALTER SYSTEM SET log_statement='mod';"
psql -h localhost -U postgres -d postgres -c "SELECT pg_reload_conf();"

# Prueba (lectura de control + INSERT + UPDATE; el login fallido se hace desde shell)
$env:PGPASSWORD = '<clave-del-postgres-local>'
psql -h localhost -U postgres -d foodstore_u5 -v ON_ERROR_STOP=1 -f .\sql\auditoria_test.sql
$env:PGPASSWORD = 'clave_incorrecta'
psql -h localhost -U app_web -d foodstore_u5 -c "SELECT 1;"   # FATAL esperado
```

Después, restaurar el logging:

```powershell
psql -h localhost -U postgres -d postgres -c "ALTER SYSTEM RESET log_statement;"
psql -h localhost -U postgres -d postgres -c "ALTER SYSTEM RESET log_connections;"
psql -h localhost -U postgres -d postgres -c "ALTER SYSTEM RESET log_disconnections;"
psql -h localhost -U postgres -d postgres -c "SELECT pg_reload_conf();"
```

## Simulacro de incidente (Parte C)

El simulacro **se ejecuta como `app_web`**, no como `postgres`; el wrapper lo hace completo y verifica que el escalamiento falle:

```powershell
# Activar captura de conexiones y SELECTs solo durante el simulacro
psql -h localhost -U postgres -d postgres -c "ALTER SYSTEM SET log_connections='on';"
psql -h localhost -U postgres -d postgres -c "ALTER SYSTEM SET log_disconnections='on';"
psql -h localhost -U postgres -d postgres -c "ALTER SYSTEM SET log_statement='all';"
psql -h localhost -U postgres -d postgres -c "SELECT pg_reload_conf();"

powershell -NoProfile -ExecutionPolicy Bypass -File .\sql\simulacro_incidente.ps1
# Debe imprimir: ESCALAMIENTO_BLOQUEADO:True

# Volver a la configuración previa
psql -h localhost -U postgres -d postgres -c "ALTER SYSTEM RESET log_statement;"
psql -h localhost -U postgres -d postgres -c "ALTER SYSTEM RESET log_connections;"
psql -h localhost -U postgres -d postgres -c "ALTER SYSTEM RESET log_disconnections;"
psql -h localhost -U postgres -d postgres -c "SELECT pg_reload_conf();"
```

El wrapper ejecuta `sql/simulacro_incidente.sql` (pasos 1-3) y `sql/simulacro_escalamiento.sql` (paso 4); ambos tienen guardas para no correrse como `postgres`.

## Scripts

| Archivo | Para qué |
|---|---|
| `sql/roles.sql` | Limpieza idempotente + roles de grupo/logins + `fn_autenticar`/`fn_resetear_password` (`SECURITY DEFINER SET search_path`) + `fn_recalcular_total` como `SECURITY DEFINER` + matriz de privilegios + default privileges. |
| `sql/verificacion_permisos.sql` | Genera la evidencia de la Parte A (roles/atributos, membresías, ACL, funciones y procedimientos, grants por tabla/columna, matriz efectiva con `admin_datos` y `sp_crear_pedido`). |
| `sql/auditoria_test.sql` | Secuencia mínima de la Parte B (lectura + INSERT + UPDATE + control de login) para ejecutar con `log_statement='mod'`. |
| `sql/simulacro_incidente.sql` | Pasos 1-3 de la Parte C (3 logins fallidos + 1 exitoso + lectura masiva); exige `current_user = app_web`. |
| `sql/simulacro_escalamiento.sql` | Paso 4: `GRANT admin_datos TO app_web`; debe fallar. |
| `sql/simulacro_incidente.ps1` | Wrapper reproducible: 1-3 + 4 como `app_web` y verificación `ESCALAMIENTO_BLOQUEADO`. |
| `sql/usuario_anon.sql` | Crea y carga `usuario_anon` con id sintético, hash sin mail real, `created_at` truncado al mes y la deja owner-only (Parte D). |
| `sql/verificacion_equivalencia.sql` | Genera la salida cruda de Q_real, Q_anon y los dos `EXCEPT` (Parte D). |

## Verificación y pruebas clave

```powershell
# Evidencia de permisos (Parte A)
$env:PGPASSWORD = '<clave-del-postgres-local>'
psql -h localhost -U postgres -d foodstore_u5 -P pager=off -o .\docs\verificacion_permisos.txt -f .\sql\verificacion_permisos.sql

# Salida cruda de la equivalencia (Parte D)
psql -h localhost -U postgres -d foodstore_u5 -P pager=off -o .\docs\verificacion_equivalencia.txt -f .\sql\verificacion_equivalencia.sql

# Alta de pedido por la vía canónica (debe funcionar y luego deshacerse).
# Se usa una here-string para que PowerShell no se coma las comillas del JSON.
$env:PGPASSWORD = '<clave-de-app_web>'
@'
BEGIN;
CALL sp_crear_pedido(1,'EFECTIVO','[{"producto_id":1,"cantidad":1}]'::jsonb);
ROLLBACK;
'@ | psql -h localhost -U app_web -d foodstore_u5 -v ON_ERROR_STOP=1

# Alta directa pedido+detalle (también debe funcionar y deshacerse)
@'
BEGIN;
INSERT INTO pedido (usuario_id, forma_pago) VALUES (1,'EFECTIVO');
INSERT INTO detalle_pedido (pedido_id, producto_id, cantidad)
VALUES (currval(pg_get_serial_sequence('pedido','id')), 1, 1);
ROLLBACK;
'@ | psql -h localhost -U app_web -d foodstore_u5 -v ON_ERROR_STOP=1

# Denegaciones esperadas
psql -h localhost -U app_web -d foodstore_u5 -c "SELECT contrasena FROM usuario;"        # permiso denegado
psql -h localhost -U app_web -d foodstore_u5 -c "GRANT admin_datos TO app_web;"          # permiso denegado
psql -h localhost -U app_web -d foodstore_u5 -c "UPDATE pedido SET total=0 WHERE id=1;"  # permiso denegado (sin UPDATE total)

# Soporte: no puede cambiar total ni rol; sí puede corregir contacto/estado
psql -h localhost -U postgres -d foodstore_u5 -c "SET ROLE rol_soporte; UPDATE pedido SET total=0 WHERE id=1;"    # denegado
psql -h localhost -U postgres -d foodstore_u5 -c "SET ROLE rol_soporte; UPDATE usuario SET rol='ADMIN' WHERE id=1;" # denegado
psql -h localhost -U postgres -d foodstore_u5 -c "SET ROLE rol_soporte; UPDATE usuario SET celular='2600000000' WHERE id=1; ROLLBACK;" # OK

# Admin: sin DELETE/TRUNCATE (borrado lógico)
$env:PGPASSWORD = '<clave-de-admin_datos>'
psql -h localhost -U admin_datos -d foodstore_u5 -c "DELETE FROM categoria WHERE id=-1;"   # denegado
psql -h localhost -U admin_datos -d foodstore_u5 -c "BEGIN; INSERT INTO categoria (nombre, descripcion) VALUES ('AdminTest','x'); ROLLBACK;" # OK
```

Credenciales de laboratorio: definí tus propias claves en `roles.sql` (variables `app_web_password`, `admin_datos_password` y `auditor_ext_password`) y no las commitees.

## Evidencia

- `docs/verificacion_permisos.txt` — roles, ACL, grants y matriz efectiva (Parte A).
- `docs/log_auditoria_prueba.txt` — fragmento real del log con `log_statement='mod'` + `FATAL` de `app_web` (Parte B).
- `docs/log_simulacro_anonimizado.txt` — log de la Parte C con mails/hashes reemplazados.
- `docs/prompt_ia_incidente.txt` y `docs/respuesta_ia_incidente.txt` — prompt y respuesta **completa** de la IA de Parte C.
- `docs/informe_auditoria.md`, `docs/informe_incidente.md` — análisis y lectura crítica.
- `docs/verificacion_equivalencia.md` + `docs/verificacion_equivalencia.txt` — tabla, doble `EXCEPT` y resultados crudos.
- `docs/kiro_roles_spec/` — `requirements.md` y `design.md`.
- `BITACORA.md` — prompts, respuestas y correcciones humanas.

## Limpieza del entorno

```powershell
# Restaurar logging (si se cambió para las pruebas)
psql -h localhost -U postgres -d postgres -c "ALTER SYSTEM RESET log_statement;"
psql -h localhost -U postgres -d postgres -c "ALTER SYSTEM RESET log_connections;"
psql -h localhost -U postgres -d postgres -c "ALTER SYSTEM RESET log_disconnections;"
psql -h localhost -U postgres -d postgres -c "SELECT pg_reload_conf();"

# Borrar base y roles del TP
psql -h localhost -U postgres -d postgres -c "DROP DATABASE IF EXISTS foodstore_u5 WITH (FORCE);"
psql -h localhost -U postgres -d postgres -c "DROP ROLE IF EXISTS app_web, auditor_ext, admin_datos, rol_app_lectura, rol_app_escritura, rol_soporte, rol_reportes, rol_auditor;"
```

Si `DROP ROLE` falla porque el rol todavía tiene objetos o privilegios, ejecutar `DROP OWNED BY <rol> CASCADE;` en la base correspondiente antes de borrarlo. `sql/roles.sql` ya hace esa limpieza al inicio, por lo que también sirve para reiniciar la práctica sin recrear el clúster.

## Nota de seguridad

Las contraseñas de los roles son de laboratorio y están en texto plano en `roles.sql` a propósito, para poder reproducir las pruebas. No usar este archivo tal cual en un entorno real: parametrizar credenciales y no versionarlas.
