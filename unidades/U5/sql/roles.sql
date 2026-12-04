-- =====================================================================
-- TP U5 Parte A — roles.sql (Food Store, Escudero/Naranjo)
-- =====================================================================

\if :{?dbname}
\else
  \set dbname foodstore_u5
\endif

-- Claves SOLO para tu entorno local: cambialas antes de ejecutar y no las
-- commitees. Se pasan a CREATE ROLE con :'variable' (psql las cita solo).
\set app_web_password 'cambiar-clave-web'
\set admin_datos_password 'cambiar-clave-admin'
\set auditor_ext_password 'cambiar-clave-auditor'

-- 0. Limpieza idempotente (permite reejecutar el script) ----------------
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM pg_namespace
             WHERE nspname = 'public'
               AND pg_get_userbyid(nspowner) <> 'pg_database_owner') THEN
    EXECUTE 'ALTER SCHEMA public OWNER TO pg_database_owner';
  END IF;
END $$;

-- 0. Revocar privilegios a nivel base, soltar objetos dependientes y dropear roles.
DO $$
DECLARE
  r text;
  roles text[] := ARRAY['app_web','auditor_ext','admin_datos',
                        'rol_app_lectura','rol_app_escritura','rol_soporte',
                        'rol_reportes','rol_auditor'];
BEGIN
  FOREACH r IN ARRAY roles LOOP
    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = r) THEN
      EXECUTE format('REVOKE ALL ON DATABASE %I FROM %I', current_database(), r);
      EXECUTE format('DROP OWNED BY %I CASCADE', r);
    END IF;
  END LOOP;
END $$;
DROP ROLE IF EXISTS app_web, auditor_ext, admin_datos,
                     rol_app_lectura, rol_app_escritura, rol_soporte,
                     rol_reportes, rol_auditor;

-- 1. Funciones de autenticacion ----------------

CREATE OR REPLACE FUNCTION fn_autenticar(p_mail TEXT, p_hash TEXT)
RETURNS BOOLEAN AS $$
  SELECT EXISTS (
    SELECT 1 FROM usuario
    WHERE mail = p_mail AND contrasena = p_hash AND eliminado = FALSE
  );
$$ LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public;
REVOKE ALL ON FUNCTION fn_autenticar(TEXT, TEXT) FROM PUBLIC;
-- El EXECUTE explicito se otorga mas abajo, cuando ya existen los roles.

CREATE OR REPLACE FUNCTION fn_resetear_password(p_mail TEXT, p_nuevo_hash TEXT)
RETURNS BOOLEAN AS $$
DECLARE v_n INT;
BEGIN
  UPDATE usuario SET contrasena = p_nuevo_hash
  WHERE mail = p_mail AND eliminado = FALSE;
  GET DIAGNOSTICS v_n = ROW_COUNT;
  RETURN v_n = 1;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public;
REVOKE ALL ON FUNCTION fn_resetear_password(TEXT, TEXT) FROM PUBLIC;

-- 1.b Trigger de total: el base lo define SECURITY INVOKER y hace UPDATE(pedido.total);
-- se ejecuta como owner para no dar ese privilegio a app_web.
DO $$ BEGIN
  IF to_regprocedure('fn_recalcular_total()') IS NULL THEN
    RAISE EXCEPTION 'Falta fn_recalcular_total(); ejecutar objects.sql antes de roles.sql';
  END IF;
END $$;
ALTER FUNCTION fn_recalcular_total() SECURITY DEFINER SET search_path = pg_catalog, public;
-- Solo se invoca como trigger; no hace falta EXECUTE para ningun rol.
REVOKE ALL ON FUNCTION fn_recalcular_total() FROM PUBLIC;

-- 2. Grupos NOLOGIN + logins separados: la app hereda permisos por membresia,
--    asi cada login conserva solo los privilegios de su funcion. -------------
CREATE ROLE rol_app_lectura   NOLOGIN;
CREATE ROLE rol_app_escritura NOLOGIN;
CREATE ROLE rol_soporte       NOLOGIN;
CREATE ROLE rol_reportes      NOLOGIN;
CREATE ROLE rol_auditor       NOLOGIN;
CREATE ROLE app_web    LOGIN PASSWORD :'app_web_password' NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION;
CREATE ROLE admin_datos LOGIN PASSWORD :'admin_datos_password' NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION;
CREATE ROLE auditor_ext LOGIN PASSWORD :'auditor_ext_password' NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION;

-- 3. Cerrar PUBLIC: sin GRANT explicito, ningun rol se conecta ni crea
--    objetos en public (evita privilegios heredados por defecto). -----------
REVOKE CREATE ON SCHEMA public FROM PUBLIC;
REVOKE ALL ON DATABASE :"dbname" FROM PUBLIC;
GRANT CONNECT ON DATABASE :"dbname" TO rol_app_lectura, rol_app_escritura, rol_soporte, rol_reportes, rol_auditor, app_web, admin_datos, auditor_ext;
GRANT USAGE ON SCHEMA public TO rol_app_lectura, rol_app_escritura, rol_soporte, rol_reportes, rol_auditor, app_web, admin_datos, auditor_ext;

-- Tablas objetivo:
-- categoria, producto, pedido, detalle_pedido: acceso tabla completa salvo matriz.
-- usuario: acceso a nivel de COLUMNA (no se otorga contrasena/celular salvo admin).

-- 4. Lectura: catalogo/pedidos y columnas no secretas de usuario;
--    no escribe porque la app publica nunca modifica datos directo. ----------
GRANT SELECT ON categoria, producto, pedido, detalle_pedido TO rol_app_lectura;
GRANT SELECT (id, nombre, apellido, mail, rol, eliminado, created_at)
  ON usuario TO rol_app_lectura;
GRANT SELECT ON v_categorias_vigentes, v_productos_vigentes, v_pedidos_resumen, v_pedido_detalle TO rol_app_lectura;

-- 5. rol_app_escritura: SELECT + alta de pedidos ----------------------------
GRANT SELECT ON categoria, producto, pedido, detalle_pedido TO rol_app_escritura;
GRANT SELECT (id, nombre, apellido, mail, rol, eliminado, created_at)
  ON usuario TO rol_app_escritura;
GRANT INSERT ON pedido, detalle_pedido TO rol_app_escritura;
GRANT UPDATE (stock) ON producto TO rol_app_escritura;
GRANT UPDATE (estado) ON pedido TO rol_app_escritura;  -- total: lo actualiza fn_recalcular_total() como SECURITY DEFINER
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO rol_app_escritura;
-- Alta canonica de pedidos del base: CALL sp_crear_pedido(...) es SECURITY INVOKER.
REVOKE ALL ON PROCEDURE sp_crear_pedido(BIGINT, forma_pago, JSONB) FROM PUBLIC;
GRANT EXECUTE ON PROCEDURE sp_crear_pedido(BIGINT, forma_pago, JSONB) TO rol_app_escritura;

-- 6. rol_soporte: SELECT amplio + UPDATE correctivo por columna, sin DELETE/DDL -
GRANT SELECT ON categoria, producto, pedido, detalle_pedido TO rol_soporte;
GRANT SELECT (id, nombre, apellido, mail, celular, rol, eliminado, created_at)
  ON usuario TO rol_soporte;
-- Soporte corrige datos de contacto y baja logica; NO cambia el rol ni secretos.
GRANT UPDATE (nombre, apellido, mail, celular, eliminado)
  ON usuario TO rol_soporte;
-- Pedido: solo estado y baja logica; el total lo mantiene el trigger.
GRANT UPDATE (estado, eliminado) ON pedido TO rol_soporte;
-- Producto: datos comerciales y stock; no id/created_at.
GRANT UPDATE (nombre, descripcion, precio, stock, disponible, imagen, categoria_id, eliminado)
  ON producto TO rol_soporte;
GRANT UPDATE (nombre, descripcion, eliminado) ON categoria TO rol_soporte;
GRANT SELECT ON v_categorias_vigentes, v_productos_vigentes, v_pedidos_resumen, v_pedido_detalle TO rol_soporte;
-- Sin GRANT INSERT/DELETE/DDL a proposito (minimo privilegio).

-- 7. Reportes: solo lectura sobre tablas/vistas; reportar nunca modifica filas.
GRANT SELECT ON categoria, producto, pedido, detalle_pedido TO rol_reportes;
GRANT SELECT (id, nombre, apellido, mail, rol, eliminado, created_at)
  ON usuario TO rol_reportes;
GRANT SELECT ON v_categorias_vigentes, v_productos_vigentes, v_pedidos_resumen, v_pedido_detalle TO rol_reportes;

-- 8. rol_auditor (adicional): SELECT sin secretos -----------------------------
GRANT SELECT ON categoria, producto, pedido, detalle_pedido TO rol_auditor;
GRANT SELECT (id, nombre, apellido, mail, rol, eliminado, created_at)
  ON usuario TO rol_auditor;
GRANT SELECT ON v_categorias_vigentes, v_productos_vigentes, v_pedidos_resumen, v_pedido_detalle TO rol_auditor;

-- 9. admin_datos: DML sin DELETE/TRUNCATE + CREATE del esquema public (sin SUPERUSER)
-- No se cambia el ownership de public ni de las tablas: administrar no debe permitir
-- DROP OWNED CASCADE accidental. DDL sobre objetos existentes queda en el owner.
-- El borrado es logico (UPDATE eliminado), por eso NO se otorga DELETE/TRUNCATE.
-- Se otorga DML solo sobre las tablas base.
GRANT SELECT, INSERT, UPDATE ON categoria, producto, usuario, pedido, detalle_pedido TO admin_datos;
GRANT SELECT ON v_categorias_vigentes, v_productos_vigentes, v_pedidos_resumen, v_pedido_detalle TO admin_datos;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO admin_datos;
GRANT CREATE ON SCHEMA public TO admin_datos;
GRANT EXECUTE ON FUNCTION fn_resetear_password(TEXT, TEXT) TO admin_datos;
GRANT EXECUTE ON PROCEDURE sp_crear_pedido(BIGINT, forma_pago, JSONB) TO admin_datos;

-- 10. Herencia: app_web = lectura+escritura; auditor_ext = solo auditor.
--     admin_datos queda fuera de toda membresia para bloquear el escalamiento.
GRANT rol_app_lectura, rol_app_escritura TO app_web;
GRANT rol_auditor TO auditor_ext;
GRANT EXECUTE ON FUNCTION fn_autenticar(TEXT, TEXT) TO rol_app_lectura, rol_app_escritura;
-- admin_datos NO se otorga a nadie (el escalamiento de Parte C debe fallar).

-- 11. Default privileges: las tablas/secuencias futuras heredan la misma
--     politica, sin repetir GRANT cada vez que se crea un objeto. ------------
-- SELECT por defecto para todos los roles de lectura (incluye soporte y auditoria).
ALTER DEFAULT PRIVILEGES FOR ROLE postgres, admin_datos IN SCHEMA public
  GRANT SELECT ON TABLES TO rol_app_lectura, rol_app_escritura, rol_soporte,
                            rol_reportes, rol_auditor;
-- admin_datos hereda DML (sin DELETE/TRUNCATE) en tablas futuras creadas por postgres.
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  GRANT SELECT, INSERT, UPDATE ON TABLES TO admin_datos;
-- Secuencias futuras: la app y admin necesitan USAGE/SELECT para inserts con identity.
ALTER DEFAULT PRIVILEGES FOR ROLE postgres, admin_datos IN SCHEMA public
  GRANT USAGE, SELECT ON SEQUENCES TO rol_app_escritura, admin_datos;
