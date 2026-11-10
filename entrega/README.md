# TPI «Food Store» — Entrega final (U1 a U8)

**Base de Datos II · Tecnicatura Universitaria en Programación**
**Equipo:** Martín Escudero y Lautaro Naranjo
**Motores:** PostgreSQL 16+ (probado en 18.6) · MongoDB 8.0.23 · SQLite 3.54.1

Esta carpeta es el **punto de entrada único** de la entrega. Reúne la capa de datos completa del proyecto: relacional, documental y móvil, con specs, scripts, evidencias, plan de mantenimiento y bitácora de IA.

**Repositorio:** https://github.com/MartinEscudero13/Escudero-Naranjo-TPI-BD

## Por dónde empezar

| Documento | Qué contiene |
|---|---|
| [`CHECKLIST.md`](CHECKLIST.md) | Objetivo → artefacto → evidencia → estado. Es la verificación rápida contra las Condiciones de Entrega. |
| [`INFORME_TECNICO_U1-U8.pdf`](../INFORME_TECNICO_U1-U8.pdf) | Informe técnico final en PDF, en la raíz del repo, con el link del repositorio. |
| [`DUIA_U1-U8.md`](DUIA_U1-U8.md) | Declaración consolidada de uso de IA, con enlaces a las bitácoras por unidad. |
| [`CODE_REVIEW_U1-U8.md`](CODE_REVIEW_U1-U8.md) | Code review final de todos los scripts (U1–U8), con decisión humana por hallazgo. |
| [`unidades/`](../unidades/) | Artefactos por unidad, con un README en cada una. |

## Estructura

```text
entrega/
├── README.md                         este archivo
├── CHECKLIST.md                      matriz de cumplimiento
├── DUIA_U1-U8.md                     declaración de uso de IA
├── CODE_REVIEW_U1-U8.md              revisión final de scripts U1–U8
└── primera-entrega/                  informe y docx de la primera entrega (U1–U3)

unidades/
├── U1/   integridad, transacciones y concurrencia
├── U2/   optimización (semana3 / semana4)
├── U3/   índices, vistas y vistas materializadas
├── U4/   normalización avanzada y desnormalización
├── U5/   administración y seguridad
├── U6/   mantenimiento, respaldo y recuperación
├── U7/   NoSQL (MongoDB)
└── U8/   SQLite, sincronización y code review
```

> El informe técnico final está en la **raíz del repositorio**: `INFORME_TECNICO_U1-U8.pdf`.

> `entrega/_historial/` existe solo en el repositorio: guarda los bundles de los repos anidados U5 y S5. No se incluye en el ZIP de entrega.

## Mapa de unidades

| Unidad | Carpeta | Qué resuelve | Evidencia principal |
|---|---|---|---|
| **U1** | [`unidades/U1`](../unidades/U1/) | Esquema relacional, integridad, transacciones, aislamiento y bloqueos | `docs/evidencia_sesiones.md`, `docs/informe_concurrencia.md` |
| **U2** | [`unidades/U2`](../unidades/U2/) | Carga masiva, índices, planes, competencia Q5 y reportes analíticos | `semana3/informe_semana3.md`, `semana4/planes/` |
| **U3** | [`unidades/U3`](../unidades/U3/) | Índices parciales, vistas y vista materializada | `TP_Unidad3_Semana5/informe_mediciones.md` |
| **U4** | [`unidades/U4`](../unidades/U4/) | FNBC, migración reversible y desnormalización controlada | `docs/evidencia_migracion_rollback.txt`, `planes/` |
| **U5** | [`unidades/U5`](../unidades/U5/) | Roles, mínimo privilegio, auditoría y simulacro de incidente | `docs/verificacion_permisos.txt`, `docs/log_auditoria_prueba.txt` |
| **U6** | [`unidades/U6`](../unidades/U6/) | Respaldo, restauración medida, mantenimiento y simulacro de desastre | `docs/informe_u6.md`, `docs/evidencias/` |
| **U7** | [`unidades/U7`](../unidades/U7/) | Modelo documental MongoDB y comparación con PostgreSQL | `evidencias/mongodb_ejecucion.txt`, `docs/informe_u7.md` |
| **U8** | [`unidades/U8`](../unidades/U8/) | SQLite, sincronización con conflictos y code review final | `food-store/docs/evidencias/`, `entrega/CODE_REVIEW_U1-U8.md` |

## Orden de construcción (relacional)

```bash
createdb foodstore
psql -d foodstore -f unidades/U1/sql/schema.sql
psql -d foodstore -f unidades/U1/sql/data.sql
psql -d foodstore -f unidades/U1/sql/objects.sql
psql -d foodstore -f unidades/U1/sql/queries.sql
```

`unidades/U1/sql/transacciones.sql` no se corre de corrido: las secciones 3 y 4 requieren dos sesiones `psql` simultáneas.

## Requisitos

- PostgreSQL 16 o superior con `psql`, `pg_dump`, `pg_restore` y `createdb` en el `PATH`.
- PowerShell 5.1 o superior (scripts de U5 y U6).
- SQLite 3.37 o superior (U8).
- MongoDB 8.x y `mongosh` (U7).
- `pandoc` y Chrome/Edge solo si se regenera el PDF de U8.

## Notas de consolidación

- Los artefactos se movieron a `unidades/` preservando la estructura interna de cada TP.
- Las versiones canónicas de U2 son las que estaban en la raíz del repo (incluyen correcciones posteriores); reemplazaron a las copias de la carpeta original.
- Los repos anidados de U5 y de la Semana 5 se convirtieron en `_historial/*.bundle` para poder versionar todo en un solo repositorio sin perder historia.
- `unidades/U3/` conserva copias de `schema.sql`, `data.sql`, `objects.sql` y `queries.sql` porque el README original de la Semana 5 usa rutas relativas `../schema.sql`.

## Estado

La matriz completa está en [`CHECKLIST.md`](CHECKLIST.md). Al cierre de esta consolidación:

- **U1–U8:** presentes y con evidencia.
- **U4:** cerrado con Kiro, migración transaccional, rollback probado y DUIA.
- **U8:** TP U8 entregado por separado; el code review consolidado U1–U8 está en `entrega/CODE_REVIEW_U1-U8.md`.
- **DUIA:** consolidada para todas las unidades.
