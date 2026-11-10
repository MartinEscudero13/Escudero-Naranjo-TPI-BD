# Informe técnico — TPI «Food Store» · U1 a U8

**Base de Datos II · Tecnicatura Universitaria en Programación**
**Equipo:** Martín Escudero y Lautaro Naranjo
**Motores:** PostgreSQL 16+ (probado en 18.6) · MongoDB 8.0.23 · SQLite 3.54.1
**Fecha de consolidación:** 9 de noviembre de 2026

Este informe resume la totalidad del trabajo integrador, desde la U1 hasta la U8, según los cinco puntos pedidos por la cátedra: qué se implementó, cómo se probó, qué resultados se obtuvieron, qué decisiones de diseño se tomaron y qué herramientas de IA se usaron. El detalle por unidad está en `unidades/U1` a `unidades/U8`; la matriz de cumplimiento, en `CHECKLIST.md`.

---

## 1. Qué se implementó en cada unidad

| Unidad | Elementos implementados | Artefactos principales |
|---|---|---|
| **U1 — Integridad, transacciones y concurrencia** | 5 tablas (`categoria`, `usuario`, `producto`, `pedido`, `detalle_pedido`), 3 ENUM, PK/FK/UNIQUE/CHECK/NOT NULL, borrado lógico transversal, 4 vistas, `calcular_total_pedido()`, 5 triggers, `sp_crear_pedido` con `SELECT … FOR UPDATE`, escenarios de atomicidad, COMMIT/ROLLBACK, aislamiento y bloqueos | `unidades/U1/sql/schema.sql`, `data.sql`, `objects.sql`, `queries.sql`, `transacciones.sql` |
| **U2 — Optimización de consultas** | Carga masiva (50.010 productos, 20.005 usuarios, 200.008 pedidos, 400.012 detalles), laboratorio Q1/Q2/Q3/QB con planes antes/después, competencia Q5 con tres estrategias, reportes analíticos con ventana y subconsultas, verificación de equivalencia por doble `EXCEPT` | `unidades/U2/semana3/`, `unidades/U2/semana4/` |
| **U3 — Índices, vistas y objetos programables** | 6 índices (3 simples + 3 parciales), 4 vistas vigentes, vista materializada de facturación, specs por objeto y verificación de equivalencia | `unidades/U3/TP_Unidad3_Semana5/` |
| **U4 — Normalización avanzada** | Refactor de `ControlLoteAlmacen` a FNBC (`responsable_deposito`, `lote_responsable`), vista de compatibilidad, migración transaccional con instantánea y rollback probado, vista materializada `mv_ventas_dia_categoria` con índice único y auditoría | `unidades/U4/sql/`, `unidades/U4/docs/kiro/` |
| **U5 — Administración y seguridad** | Roles de grupo y login (`app_web`, `admin_datos`, `auditor_ext`, `rol_app_lectura`, `rol_app_escritura`, `rol_soporte`, `rol_reportes`, `rol_auditor`), mínimo privilegio por columna, `SECURITY DEFINER` acotado, auditoría con `log_connections`/`log_disconnections`/`log_statement`, simulacro de acceso indebido y escalamiento, anonimización con equivalencia | `unidades/U5/sql/`, `unidades/U5/docs/kiro_roles_spec/` |
| **U6 — Mantenimiento** | Respaldo `pg_dump -Fc` con SHA256 y huella de 17 métricas, restauración medida (RTO/RPO), `health_check.sql`, `maintenance.sql` condicional, `metricas.sql`, `validacion_restore.sql`, tarea programada de respaldo | `unidades/U6/scripts/`, `unidades/U6/sql/` |
| **U7 — NoSQL** | Colección `pedidos` en MongoDB con cliente y líneas embebidos, validador `$jsonSchema` + `$expr`, índices únicos, 5 pedidos y 10 líneas migradas, consultas documentales y equivalentes en PostgreSQL | `unidades/U7/consultas_mongodb.js`, `consultas_postgresql.sql` |
| **U8 — Móvil e integración** | Esquema SQLite `STRICT` (`producto_cache`, `pedido_borrador`, `item_borrador`, `cola_sync`), importación de instantánea, semáforo de sincronización, casos C2–C6 de conflicto, parches `sp_crear_pedido_v2` e `ix_usuario_mail_vigente_drop`, code review final | `unidades/U8/food-store/movil/`, `servidor/`, `docs/` |

**Cobertura transversal:** la capa de datos queda completa en los tres motores (relacional, documental y móvil), con specs de Kiro en U4, U5 y U8, scripts versionados, plan de mantenimiento y bitácora de IA.

---

## 2. Cómo se probó

### 2.1 Protocolo general

Todo script generado con IA se leyó línea por línea y se ejecutó primero sobre una **copia** o dentro de una **transacción reversible**, con respaldo previo cuando correspondía. Nunca se ejecutó una migración directamente sobre `foodstore`.

| Prueba | Cómo se hizo | Evidencia |
|---|---|---|
| Atomicidad U1 | Dos `CALL sp_crear_pedido` inválidos (producto inexistente y cantidad 0); conteos antes/después | `unidades/U1/docs/evidencia_sesiones.md` |
| COMMIT vs ROLLBACK U1 | Dos secuencias equivalentes sobre `producto.stock`, una confirmada y otra revertida | `unidades/U1/docs/evidencia_sesiones.md` |
| Aislamiento U1 | Dos sesiones `psql`: lectura no repetible y phantom reads con `READ COMMITTED` vs `SERIALIZABLE` | `unidades/U1/docs/informe_concurrencia.md` |
| Bloqueos U1 | Producto con `stock = 1`; sesión A toma `FOR UPDATE`, sesión B vende y espera | `unidades/U1/docs/evidencia_sesiones.md` |
| Optimización U2 | `EXPLAIN (ANALYZE, BUFFERS, TIMING)` antes/después; competencia Q5 con tres estrategias | `unidades/U2/semana3/planes/`, `semana4/planes/` |
| Equivalencia U2 | Doble `EXCEPT` entre consultas alternativas | `unidades/U2/semana4/parte3_verificacion.sql` |
| Índices y vistas U3 | Planes antes/después y doble `EXCEPT` de cada vista | `unidades/U3/TP_Unidad3_Semana5/*/planes/` |
| Migración U4 | `foodstore_u4` creada desde `foodstore`; ejecución de ida, rollback y re-migración | `unidades/U4/docs/evidencia_migracion_rollback.txt` |
| Desnormalización U4 | `EXPLAIN ANALYZE` de la consulta base y de la MV; auditoría con doble `EXCEPT` | `unidades/U4/planes/plan_antes.txt`, `plan_despues.txt` |
| Permisos U5 | `SET ROLE` y logins reales; denegaciones esperadas (`SELECT contrasena`, `GRANT admin_datos`, `UPDATE total`) | `unidades/U5/docs/verificacion_permisos.txt` |
| Auditoría U5 | `log_statement='mod'` + login fallido desde shell; lectura del log | `unidades/U5/docs/log_auditoria_prueba.txt` |
| Incidente U5 | Wrapper `simulacro_incidente.ps1` como `app_web`; 3 logins fallidos + lectura masiva + intento de escalamiento | `unidades/U5/docs/log_simulacro_anonimizado.txt` |
| Respaldo U6 | `pg_dump -Fc` + SHA256 + TOC + huella de métricas; rutas de fallo controladas | `unidades/U6/docs/evidencias/` |
| Restauración U6 | `createdb` + `pg_restore --exit-on-error` + validaciones + comparación 1 a 1 + RTO/RPO | `unidades/U6/docs/evidencias/restore_*` |
| Mantenimiento U6 | `health_check` antes/después; `maintenance.sql` condicional e idempotente | `unidades/U6/docs/evidencias/maintenance_*` |
| MongoDB U7 | `mongosh` sobre `foodstore_nosql`; `insertMany`, `countDocuments`, consultas a–d y validador | `unidades/U7/evidencias/mongodb_ejecucion.txt` |
| Equivalencia U7 | Mismas consultas en PostgreSQL; comparación de cantidades e IDs | `unidades/U7/evidencias/postgresql_ejecucion.txt` |
| SQLite U8 | `sqlite3` con `PRAGMA foreign_keys=ON`; COMMIT/ROLLBACK, C1 y C7 | `unidades/U8/food-store/docs/evidencias/pruebas_sqlite.txt` |
| Sincronización U8 | Casos C2–C6 sobre copia `foodstore_movil_casos.db`; conflicto de precio, stock, baja lógica, sin cambios y reenvío | `unidades/U8/food-store/docs/evidencias/casos_c2_c6.txt` |
| Code review U8 | Revisión de U1–U8; hallazgos corregidos, aceptados o descartados con verificación | `entrega/CODE_REVIEW_U1-U8.md` |

### 2.2 Simulacro de desastre (U6)

El simulacro se ejecutó contra reloj: se tomó el último respaldo, se creó `foodstore_restore_test`, se restauró con `pg_restore`, se corrieron las validaciones y se compararon las 17 métricas de la huella. `foodstore` no se tocó en ningún momento.

### 2.3 Casos de conflicto de sincronización (U8)

| Caso | Preparación | Resultado |
|---|---|---|
| C2 | Borrador con precio viejo; el servidor sube el precio | `CONFLICTO`; al aceptar el precio nuevo → `SIMULADO_APROBADO` |
| C3 | Stock 10, cantidad 11 | `RECHAZADO` por stock |
| C4 | El servidor da de baja lógica el producto | `RECHAZADO`; la fila local queda `eliminado = 1` |
| C5 | Borrador sin cambios | `SIMULADO_APROBADO` |
| C6 | Reenvío del mismo `solicitud_uuid` | Error de PK; el semáforo no reevalúa (`changes() = 0`) |

---

## 3. Qué resultados se obtuvieron

### 3.1 U1 — Integridad y concurrencia

- Atomicidad: conteos idénticos antes/después de dos `CALL` inválidos (6 pedidos / 11 detalles); nada inválido persistió.
- COMMIT: `stock 110 → 160`; ROLLBACK posterior: volvió a 160.
- Lectura no repetible: con `READ COMMITTED` la segunda lectura cambió (25 → 20); con `SERIALIZABLE` se mantuvo estable.
- Bloqueo: la sesión B esperó hasta el COMMIT de A y luego falló con `Stock insuficiente (producto 3)`; el stock nunca quedó negativo.
- Phantom read: el `COUNT` de pedidos PENDIENTE pasó de 2 → 3 en `READ COMMITTED`; estable en `SERIALIZABLE`.

### 3.2 U2 — Optimización

| Consulta | Antes | Después | Decisión |
|---|---:|---:|---|
| Q1 — productos cat. 2 + precio | 13,221 ms | 11,071 ms | Índice parcial aceptado |
| Q2 — historial usuario 42 | 0,323 ms | 0,653 ms | Descartado (mismo plan) |
| Q3 — top 5 vendidos | 367,893 ms | 296,487 ms | Descartado (caché) |
| QB — facturación por mes | 620,769 ms | 715,709 ms | Sin mejora |
| Q5-E1 — competencia | 15,272 ms | ~10,2 ms (1,5x) | Ganador conservado |
| Q5-E2 — covering | — | planner lo ignoró | Descartado |

### 3.3 U3 — Índices y vistas

- Índices parciales: 1.568 kB vs 6.896 kB de la tabla.
- Vista materializada de facturación: 330 ms → 0,1 ms.
- Equivalencia de las 4 vistas: 0 filas en el doble `EXCEPT`.

### 3.4 U4 — Normalización y desnormalización

- Migración FNBC: 3 filas legadas → R1 = 2 filas, R2 = 3 filas, vista = 3 filas.
- Doble `EXCEPT`: 0 en ambos sentidos.
- DF2: 0 responsables con más de un depósito.
- Rollback: 3 filas restauradas, diferencias 0.
- Re-migración posterior: OK.
- Desnormalización: 52,106 ms → 0,083 ms (factor ~600–1000), 4 filas idénticas.

### 3.5 U5 — Seguridad

- Roles y permisos verificados: `app_web` no puede leer `usuario.contrasena`, no puede `GRANT admin_datos` y no puede `UPDATE pedido.total`.
- `rol_soporte` puede corregir contacto/estado, pero no `total` ni `rol`.
- `admin_datos` no tiene `DELETE`/`TRUNCATE` (borrado lógico).
- Simulacro: `ESCALAMIENTO_BLOQUEADO:True`; el log reconstruye 3 logins fallidos, 1 exitoso, lectura masiva y el intento de escalamiento denegado.
- Anonimización: agregación por rol y mes equivalente (ADMIN 1 + USUARIO 4 en ambas), doble `EXCEPT` = 0.

### 3.6 U6 — Mantenimiento y desastre

- RTO observado: **1,56 s** (objetivo ≤ 15 min).
- RPO observado: **0,19 min** (11,4 s desde el respaldo; peor caso diario 24 h).
- `pg_restore`: código 0, 0 avisos.
- 17/17 métricas iguales; `VALIDACION_GLOBAL: OK`.
- `pedido`: 11 tuplas muertas (64,71 %) detectadas y reclamadas con `VACUUM (VERBOSE, ANALYZE)`; segunda corrida idempotente (0 sentencias).
- Rutas de fallo probadas: base inexistente, `pg_dump` con `-Z 99`, restauración sobre `foodstore` rechazada.

### 3.7 U7 — NoSQL

- 5 pedidos y 10 líneas migradas; `insertMany` acknowledged y `countDocuments()` = 5.
- Consulta por estado `TERMINADO`: 2/2 (ids 1 y 4).
- Consulta por producto 7: 3/3 (ids 2, 4 y 6).
- Validador de totales: acepta los 5 pedidos y rechaza el pedido 5 inconsistente.
- Precio histórico: el detalle conserva 900.00 aunque el producto pase a 1500.00.

### 3.8 U8 — Móvil e integración

- SQLite: 4 tablas `STRICT` + staging; COMMIT/ROLLBACK con conteos que vuelven atrás.
- C1: catálogo disponible sin PostgreSQL.
- C7: cantidad 0 falla por `CHECK` y producto inexistente por `FOREIGN KEY`, sin filas nuevas.
- C2–C6: los cinco casos se resuelven según la regla “el móvil propone, el servidor dispone”.
- `verificar_sin_cambios.sql`: `5 / 9 / 350 / 33300.00 / 5` antes y después.
- Code review: 11 hallazgos de U1–U8; 4 corregidos, 5 aceptados y 2 descartados con medición.

---

## 4. Qué decisiones de diseño se tomaron

### 4.1 Refactorización y normalización (U4)

- Se eligió **renombrar** el legado en lugar de borrarlo: la migración queda auditable y el rollback es verificable.
- La instantánea `control_lote_almacen_respaldo` es la referencia del rollback; no se reconstruye “a mano”.
- La vista `v_control_lote_almacen` conserva la forma original para no romper consultas existentes.
- La desnormalización se implementó como **vista materializada reversible**, no como columnas duplicadas en las tablas operativas.
- `REFRESH MATERIALIZED VIEW CONCURRENTLY` exige índice único: se creó `ux_mv_ventas_dia_cat`.

### 4.2 Roles y permisos (U5)

- **Mínimo privilegio:** `rol_app_lectura` solo `SELECT`; `rol_app_escritura` solo lo necesario para `sp_crear_pedido`; `rol_soporte` por columna; `admin_datos` sin `DELETE`/`TRUNCATE`.
- Se rechazó la propuesta de IA de `GRANT ALL` + `SUPERUSER` “para simplificar”.
- El trigger de total se declara `SECURITY DEFINER` con `search_path` fijo para que la app no pueda fijar totales a mano.
- `usuario_anon` es owner-only y usa id sintético, hash sin mail real y fecha truncada al mes.

### 4.3 Mantenimiento (U6)

- Formato custom `-Fc` en lugar de SQL plano: permite `pg_restore` selectivo, compresión y verificación del TOC.
- Huella de 17 métricas junto al `.dump`: el simulacro falla si una sola difiere.
- `VACUUM FULL` prohibido: lock `ACCESS EXCLUSIVE` + reescritura completa. Se usa `VACUUM` simple o `ANALYZE` condicional.
- `pg_dump -w`: en una tarea programada, un prompt de contraseña cuelga el proceso.

### 4.4 Documental vs. relacional (U7)

- **PostgreSQL sigue siendo la fuente de verdad.** Aporta integridad declarativa (FK, CHECK, UNIQUE), transacciones ACID y triggers que mantienen el total.
- MongoDB se usa como **proyección de lectura** del pedido completo: un `findOne` devuelve cliente y líneas sin JOINs.
- Se descartó migrar todo el dominio: replicar las reglas en MongoDB exige validador, índices y lógica de aplicación, con mayor superficie de error.
- El embedding conserva el snapshot histórico (nombre y precio al momento de la compra).

### 4.5 Móvil (U8)

- Precio en **centavos** (`INTEGER`) para evitar errores de punto flotante.
- Tablas `STRICT` + `CHECK` + `PRAGMA foreign_keys = ON`; SQLite no tiene ENUM.
- Baja lógica también en la tablet: `producto_cache` nunca borra filas.
- `cola_sync.solicitud_uuid` como PK: reenviar el mismo UUID falla y el semáforo no reevalúa.
- **La tablet no confirma ventas:** `SIMULADO_APROBADO` es un veredicto local; el servidor revalida stock, precio y usuario.

---

## 5. Qué herramientas de IA se utilizaron

| Herramienta | Unidades | Finalidad | Aceptado / descartado |
|---|---|---|---|
| **OpenCode (Plan/Build)** | U1–U8 | Generación y revisión de SQL, triggers, procedimientos, scripts de administración, semáforo SQLite, documentación y planes de prueba | Aceptado con correcciones en todos los casos; se rechazaron `GRANT ALL`/`SUPERUSER`, índices sin mejora, simulador Python y migración sin transacción |
| **Kiro (spec-driven)** | U4, U5, U8 | Especificaciones EARS, diseño y tareas | Aceptado como estructura; el equipo completó requisitos, verificaciones y decisiones |
| **Asistente de la cátedra** | U7 | Contraste de afirmaciones sobre MongoDB vs. PostgreSQL | Se aceptaron A y B con precisiones (round-trips, no “una sola operación de disco”; el congelamiento del precio no depende de FK/ACID) |
| **OpenCode (code review)** | U1–U8 | Revisión final de todos los scripts | 11 hallazgos: 4 corregidos, 5 aceptados/documentados, 2 descartados con medición |

Los prompts representativos, las respuestas y las correcciones humanas están en:

- `unidades/U1/docs/duia.md`
- `unidades/U2/semana3/duia.md` y `unidades/U2/semana4/duia_tp4.md`
- `unidades/U3/TP_Unidad3_Semana5/duia.md`
- `unidades/U4/docs/duia_u4.md`
- `unidades/U5/BITACORA.md`
- `unidades/U6/BITACORA.md`
- `unidades/U7/evidencias/ia_consulta.txt` e `informe_u7.md` §C6
- `unidades/U8/food-store/docs/DUIA.md` y `bitacora_ia.md`

La declaración consolidada está en [`DUIA_U1-U8.md`](DUIA_U1-U8.md).

---

## 6. Protocolo de uso de IA sobre datos

- **Lectura y prueba previa:** ningún script se ejecutó sin leerlo, comprenderlo y probarlo sobre una copia o dentro de una transacción reversible.
- **Datos:** se trabajó con datos ficticios del seed; no se enviaron contraseñas, mails ni datos personales reales a la IA. En U5 se usó `usuario_anon` y logs anonimizados.
- **DUIA:** todo uso de IA se declara por unidad y en la DUIA consolidada, con herramienta, finalidad y prompts.
- **Defensa:** cada script y cada decisión pueden explicarse oralmente; lo que no se pudo verificar se declara como limitación.

### Limitaciones declaradas

1. La prueba concurrente de deadlock de `sp_crear_pedido_v2` no se pudo reproducir con dos sesiones en el entorno de un solo backend; el orden determinista de locks se verificó por inspección.
2. `restore_test.ps1` restaura datos y objetos, pero no roles ni grants de U5; después de una recuperación real hay que reaplicar `unidades/U5/sql/roles.sql`.
3. La migración a MongoDB excluye el pedido 5 por una inconsistencia del seed (`total = 700.00` vs. líneas activas `0.00`); el validador lo rechaza y la deuda queda documentada.
4. La tarea programada de respaldo se entrega como script (`programar_backup.ps1`); no se registró en la máquina de entrega para no alterar el entorno del alumno.

---

## 7. Conclusión

La entrega cubre **U1 a U8** con evidencia verificable: esquema relacional íntegro, optimización medida, normalización hasta FNBC con migración reversible, seguridad por mínimo privilegio con auditoría y simulacro, mantenimiento con restauración medida (RTO 1,56 s), modelo documental con comparación técnica, y base SQLite con sincronización y conflictos resueltos. La capa de datos queda completa y lista para la defensa.
