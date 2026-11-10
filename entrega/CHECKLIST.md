# Checklist de entrega — TPI «Food Store» U1–U8

**Equipo:** Escudero / Naranjo · **Fecha:** 9 de noviembre de 2026
**Uso:** marcar cada objetivo contra su artefacto y su evidencia. Un objetivo sin evidencia independiente no se considera cumplido.

## 1. Objetivos de la segunda entrega (U4–U8)

| # | Objetivo | Estado | Artefacto | Evidencia |
|---|---|---|---|---|
| U4.1 | Refactor de esquema heredado con redundancias validado contra DFs y llevado a FNBC | ✅ | `unidades/U4/sql/01_migrar_fnbc_transaccional.sql`, `docs/kiro/design.md` | `docs/evidencia_migracion_rollback.txt` (3 filas, doble `EXCEPT` = 0, DF2 OK) |
| U4.2 | Migración sin pérdida en transacciones reversibles, especificada en Kiro, con plan de reversión | ✅ | `unidades/U4/sql/01_…`, `02_rollback_fnbc.sql`, `docs/kiro/requirements.md` | Ida, rollback y re-migración reales sobre `foodstore_u4` |
| U4.3 | Decisiones de desnormalización controlada documentadas | ✅ | `unidades/U4/sql/tp_desnormalizacion_top_categorias.sql`, `informe` U4 | 52,106 ms → 0,083 ms; auditoría con doble `EXCEPT` |
| U5.1 | Esquema de usuarios, roles y permisos por mínimo privilegio | ✅ | `unidades/U5/sql/roles.sql`, `docs/kiro_roles_spec/` | `docs/verificacion_permisos.txt`; denegaciones probadas |
| U5.2 | Auditoría de accesos y operaciones + simulacro de acceso indebido + contención | ✅ | `auditoria_test.sql`, `simulacro_incidente.ps1` | `log_auditoria_prueba.txt`, `log_simulacro_anonimizado.txt`, `informe_incidente.md` |
| U5.3 | Auditoría de seguridad asistida por IA con decisión humana documentada | ✅ | `BITACORA.md`, `informe_auditoria.md` | Rechazo documentado de `GRANT ALL`/`SUPERUSER` |
| U6.1 | Plan de mantenimiento: respaldo, restauración, estadísticas, limpieza e integridad; automatizado y documentado | ✅ | `unidades/U6/scripts/backup_foodstore.ps1`, `restore_test.ps1`, `programar_backup.ps1`, `sql/*` | `docs/evidencias/` (respaldo, TOC, fallos, mantenimiento idempotente) |
| U6.2 | Simulacro de desastre contra reloj + informe post-incidente | ✅ | `unidades/U6/docs/informe_u6.md` | RTO 1,56 s; RPO 0,19 min; 17/17 métricas; `pg_restore` 0 avisos |
| U7.1 | Modelo documental + consultas verificadas sobre datos reales | ✅ | `unidades/U7/consultas_mongodb.js` | `evidencias/mongodb_ejecucion.txt` (5 pedidos, 10 líneas, consultas a–d) |
| U7.2 | Comparación documental vs. relacional + justificación tecnológica | ✅ | `unidades/U7/consultas_postgresql.sql`, `docs/informe_u7.md` | `evidencias/postgresql_ejecucion.txt`; 2/2 y 3/3 con IDs coincidentes |
| U8.1 | Base SQLite + sincronización especificadas en Kiro y generadas con OpenCode | ✅ | `unidades/U8/food-store/movil/schema_sqlite.sql`, `semaforo.sql`, `docs/kiro/` | `docs/evidencias/pruebas_sqlite.txt` |
| U8.2 | Sincronización simulada con conflictos probados y resolución demostrada | ✅ | `movil/casos/C2–C6`, `servidor/casos/` | `docs/evidencias/casos_c2_c6.txt` |
| U8.3 | Code review final de todos los scripts de la cursada con decisión humana | ✅ | `entrega/CODE_REVIEW_U1-U8.md` | 11 hallazgos U1–U8: 4 corregidos, 5 aceptados, 2 descartados |
| — | Capa de datos completa (relacional, documental y móvil) | ✅ | `unidades/U1` a `unidades/U8` | Ver este checklist y los README por unidad |
| — | Specs, scripts versionados, plan de mantenimiento y bitácora de IA | ✅ | `unidades/*/docs/`, `unidades/*/BITACORA.md`, Git | Commit de consolidación |
| — | Informe técnico con los 5 puntos pedidos | ✅ | `INFORME_TECNICO_U1-U8.pdf` (raíz) | Informe final en PDF |
| — | DUIA (herramienta, finalidad, prompts) | ✅ | `entrega/DUIA_U1-U8.md` + DUIA/bitácoras por unidad | Enlaces por unidad |

## 2. Base de la primera entrega (U1–U3)

| # | Objetivo | Estado | Artefacto | Evidencia |
|---|---|---|---|---|
| U1.1 | Modelo relacional con PK/FK/UNIQUE/CHECK/NOT NULL | ✅ | `unidades/U1/sql/schema.sql` | DDL ejecutable; 5 tablas + 3 ENUM |
| U1.2 | Integridad, borrado lógico y objetos programables | ✅ | `unidades/U1/sql/objects.sql` | 4 vistas, 5 triggers, `sp_crear_pedido` |
| U1.3 | Transacciones, aislamiento y concurrencia | ✅ | `unidades/U1/sql/transacciones.sql` | `docs/evidencia_sesiones.md`, `docs/informe_concurrencia.md` |
| U2.1 | Carga masiva y optimización medida | ✅ | `unidades/U2/semana3/` | Planes antes/después; Q1 y Q5-E1 aceptados |
| U2.2 | Reportes analíticos y verificación de equivalencia | ✅ | `unidades/U2/semana4/` | Doble `EXCEPT` = 0 |
| U3.1 | Índices parciales y vistas | ✅ | `unidades/U3/TP_Unidad3_Semana5/` | `informe_mediciones.md`; equivalencia 0 filas |
| U3.2 | Vista materializada | ✅ | `ParteC/materializadas.sql` | 330 ms → 0,1 ms |

## 3. Protocolo obligatorio de IA

| Requisito | Estado | Cómo se cumple |
|---|---|---|
| Leer, comprender y probar cada script antes de ejecutarlo | ✅ | Todos los scripts se ejecutaron sobre copia o transacción; ver §2 del informe técnico |
| No enviar datos personales/sensibles a la IA | ✅ | Datos ficticios, `usuario_anon`, logs anonimizados, CSV sin usuarios |
| Declarar todo uso de IA (DUIA) | ✅ | `entrega/DUIA_U1-U8.md` + bitácoras por unidad |
| Poder explicar cada script en la defensa | ✅ | `defensa.md` de U8 y guiones por unidad; limitaciones declaradas |

## 4. Checklist final de entrega

- [x] U1 a U8 presentes y con README propio.
- [x] U4 con Kiro, transacción, rollback y evidencia real.
- [x] Code review consolidado U1–U8 en `entrega/CODE_REVIEW_U1-U8.md`.
- [x] DUIA consolidada.
- [x] Informe técnico U1–U8 en PDF, con link del repositorio.
- [x] Índice maestro en `entrega/README.md`.
- [x] Repos anidados convertidos en bundles (`entrega/_historial/`).
- [x] Scripts de U6 con opción de programación (`programar_backup.ps1`).
- [x] Anexo de migración transaccional y rollback agregado al docx de U4 (2026-11-09).
- [x] TP U8 entregado por separado; el TPI no duplica su ZIP interno.
- [x] Historial de 11 commits por unidad en la rama `main`.
- [x] Push al repositorio remoto: https://github.com/MartinEscudero13/Escudero-Naranjo-TPI-BD

## 5. Limitaciones declaradas

1. La prueba concurrente de deadlock de `sp_crear_pedido_v2` no se pudo reproducir con dos sesiones en el entorno de un solo backend; el orden de locks se verificó por inspección.
2. `restore_test.ps1` restaura datos y objetos, pero no roles ni grants de U5; se reaplican con `unidades/U5/sql/roles.sql`.
3. La migración a MongoDB excluye el pedido 5 por una inconsistencia del seed; el validador lo rechaza y la deuda queda documentada.
4. La tarea programada de respaldo se entrega como script; no se registró en la máquina para no alterar el entorno.
