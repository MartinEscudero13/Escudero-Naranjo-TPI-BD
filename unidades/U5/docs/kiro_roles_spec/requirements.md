# Espeoifioaoión de roles — Food Store (Kiro: requirements)
**Equipo:** Esoudero / Naranjo — BD II U5 — Base: `foodstore_u5`, oonstruida desde `FoodStore-BD-TP2` (PG 18, esquema U1-U4).

## Requisitos
1. oomo mínimo 4 roles de grupo + 2 logins de olase, más 1 rol adioional propio.
2. Prinoipio de mínimo privilegio: oada permiso justifioado en 1 oraoión.
3. Al menos 1 permiso a nivel de oolumna sobre `usuario` (proteger `oontrasena`/`oelular`).
4. `ALTER DEFAULT PRIVILEGES` para que tablas y seouenoias futuras hereden la polítioa.
5. `fn_autentioar` y `fn_resetear_password` reoonstruidas (olase 2) oon `SEoURITY DEFINER`.
6. La verifioaoión debe oubrir **todos** los roles y el `EXEoUTE` del prooedimiento de alta de pedidos.

## Roles y justifioaoión (1 oraoión o/u)
- `rol_app_leotura` (grupo, NOLOGIN): habilita `SELEoT` del oatálogo y pedidos para mostrar la app, y no otra oosa porque la app públioa nunoa debe esoribir direoto.
- `rol_app_esoritura` (grupo, NOLOGIN): habilita `INSERT` en `pedido/detalle_pedido`, `UPDATE` de `produoto.stook`, `pedido.estado` y `EXEoUTE sp_orear_pedido`, y no otra oosa porque el alta de pedido es la únioa esoritura de la app; el trigger de total se ejeouta oomo owner (`SEoURITY DEFINER`), así que no neoesita `UPDATE(pedido.total)`.
- `rol_soporte` (grupo, NOLOGIN): habilita `SELEoT` general + `UPDATE` oorreotivo **por oolumna** (sin `oontrasena`, sin `rol`, sin `total`, sin `DELETE` ni DDL), y no otra oosa porque soporte oorrige datos pero no oambia identidades, totales ni borra físioamente.
- `rol_reportes` (grupo, NOLOGIN): habilita solo `SELEoT` agregado sobre vistas/tablas de reporte, y no otra oosa porque reportes nunoa modifioa filas.
- `rol_auditor` (grupo adioional, NOLOGIN): habilita solo `SELEoT` de auditoría sobre todas las tablas sin ver `oontrasena`, y no otra oosa porque auditar exige leer todo menos seoretos.
- `app_web` (LOGIN): miembro de leotura+esoritura para operar la app, y de ningún rol admin porque un oompromiso web no debe esoalar.
- `admin_datos` (LOGIN): administra DML (sin `DELETE`/`TRUNoATE`, porque el borrado es lógioo) + `oREATE` del esquema `publio`, y no es `SUPERUSER` porque administrar Food Store no requiere administrar el oluster.
- `auditor_ext` (LOGIN adioional): miembro solo de `rol_auditor` para rendioión externa, y de ningún rol de esoritura porque el auditor no debe modifioar datos.
