-- =====================================================================
-- TP U5 — verificacion_permisos.sql (Food Store, Escudero/Naranjo)
-- Genera la evidencia completa de la Parte A.
-- =====================================================================

\qecho === ROLES (salida literal de psql) ===
\du

\qecho
\qecho === ROLES DEL TP (atributos) ===
select rolname, rolsuper, rolcanlogin, rolcreatedb, rolcreaterole, rolreplication
from pg_roles
where rolname in ('rol_app_lectura','rol_app_escritura','rol_soporte',
                  'rol_reportes','rol_auditor','app_web','admin_datos','auditor_ext')
order by rolname;

\qecho
\qecho === MEMBRESIAS (pg_auth_members) ===
select r.rolname as rol, m.rolname as miembro, am.admin_option
from pg_auth_members am
join pg_roles r on r.oid = am.roleid
join pg_roles m on m.oid = am.member
where r.rolname like 'rol\_%' or r.rolname in ('app_web','admin_datos','auditor_ext')
order by 1,2;

\qecho
\qecho === OWNER Y ACL DEL ESQUEMA public ===
select nspname, pg_get_userbyid(nspowner) as owner, nspacl
from pg_namespace where nspname = 'public';

\qecho
\qecho === ACL DE LA BASE foodstore_u5 ===
select datname, datacl from pg_database where datname = current_database();

\qecho
\qecho === FUNCIONES Y PROCEDIMIENTOS DEL TP (SECURITY DEFINER / search_path / ACL) ===
select p.proname,
       p.prokind,
       p.prosecdef as security_definer,
       pg_get_userbyid(p.proowner) as owner,
       p.proconfig as search_path,
       p.proacl
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and (p.proname like 'fn\_%' or p.proname like 'sp\_%')
order by 1;

\qecho
\qecho === DEFAULT PRIVILEGES (tablas/secuencias futuras) ===
select pg_get_userbyid(d.defaclrole) as owner, n.nspname, d.defaclobjtype, d.defaclacl
from pg_default_acl d
left join pg_namespace n on n.oid = d.defaclnamespace
order by 1,3;

\qecho
\qecho === GRANTS POR TABLA (todos los roles del TP) ===
select grantee, table_name, privilege_type
from information_schema.role_table_grants
where table_schema = 'public'
  and grantee in ('rol_app_lectura','rol_app_escritura','rol_soporte','rol_reportes',
                  'rol_auditor','app_web','admin_datos','auditor_ext')
order by 1,2,3;

\qecho
\qecho === GRANTS POR COLUMNA: usuario ===
select grantee, column_name, privilege_type
from information_schema.role_column_grants
where table_schema = 'public' and table_name = 'usuario'
  and grantee in ('rol_app_lectura','rol_app_escritura','rol_soporte','rol_reportes',
                  'rol_auditor','app_web','admin_datos','auditor_ext')
order by 1,2,3;

\qecho
\qecho === GRANTS POR COLUMNA: producto y pedido ===
select grantee, table_name, column_name, privilege_type
from information_schema.role_column_grants
where table_schema = 'public' and table_name in ('producto','pedido')
  and grantee in ('rol_app_lectura','rol_app_escritura','rol_soporte','rol_reportes',
                  'rol_auditor','app_web','admin_datos','auditor_ext')
order by 1,2,3;

\qecho
\qecho === MATRIZ EFECTIVA (has_column_privilege / has_table_privilege / has_function_privilege) ===
select r.rolname as quien,
       has_column_privilege(r.rolname::name,'usuario','contrasena','SELECT')  as lee_contrasena,
       has_column_privilege(r.rolname::name,'usuario','celular','SELECT')     as lee_celular,
       has_table_privilege (r.rolname::name,'usuario','DELETE')              as borra_usuario,
       has_table_privilege (r.rolname::name,'pedido','DELETE')               as borra_pedido,
       has_table_privilege (r.rolname::name,'pedido','INSERT')               as ins_pedido,
       has_column_privilege(r.rolname::name,'producto','stock','UPDATE')     as upd_stock,
       has_column_privilege(r.rolname::name,'producto','precio','UPDATE')    as upd_precio,
       has_column_privilege(r.rolname::name,'pedido','total','UPDATE')       as upd_total,
       has_column_privilege(r.rolname::name,'usuario','rol','UPDATE')        as upd_rol,
       has_function_privilege(r.rolname::name,'sp_crear_pedido(bigint,forma_pago,jsonb)','EXECUTE') as exec_sp_crear_pedido,
       has_function_privilege(r.rolname::name,'fn_autenticar(text,text)','EXECUTE')                  as exec_fn_autenticar
from (values ('app_web'),('rol_app_lectura'),('rol_app_escritura'),('rol_soporte'),
             ('rol_reportes'),('rol_auditor'),('auditor_ext'),('admin_datos')) as r(rolname)
order by 1;
