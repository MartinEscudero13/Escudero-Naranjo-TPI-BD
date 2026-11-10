# FoodStore-BD — Instrucciones para el agente

## Idioma
- Responder al usuario en español.
- Escribir explicaciones, comentarios, documentación e instrucciones generadas en español, salvo que el usuario pida explícitamente otro idioma.
- Mantener código, comandos, nombres de archivo, nombres de API e identificadores técnicos en su forma original.
- Todo el contenido de AGENTS.md, incluidas sus propias secciones, debe estar en español.

## Tipo de proyecto
Proyecto puro de PostgreSQL 16+ para el núcleo relacional, con extensiones documental (MongoDB) y móvil (SQLite). Sin frontend ni API. Toda la interacción es vía scripts SQL y scripts de administración en PowerShell.

## Orden de ejecución (crítico)
Los scripts de la base relacional **deben** correr en este orden exacto:

```bash
psql -d foodstore -f unidades/U1/sql/schema.sql    # 1. Tipos, tablas, restricciones, índices
psql -d foodstore -f unidades/U1/sql/data.sql      # 2. Datos de carga inicial
psql -d foodstore -f unidades/U1/sql/objects.sql   # 3. Vistas, funciones, triggers, procedimiento
psql -d foodstore -f unidades/U1/sql/queries.sql    # 4. Consultas de historias de usuario + analítica
```

`unidades/U1/sql/transacciones.sql` **no** se ejecuta como script: contiene escenarios manuales que requieren dos sesiones `psql` simultáneas.

## Estructura de la entrega
- `entrega/` — README maestro, checklist, informe técnico U1–U8, DUIA consolidada y primera entrega.
- `unidades/U1` a `unidades/U8` — artefactos por unidad, cada una con su README.
- `unidades/U1/sql/` — base relacional canónica.
- `unidades/U2/` — optimización (semana 3 y semana 4).
- `unidades/U3/` — índices, vistas y vistas materializadas.
- `unidades/U4/` — FNBC, migración transaccional y desnormalización.
- `unidades/U5/` — roles, auditoría y simulacro de incidente.
- `unidades/U6/` — respaldo, restauración y mantenimiento.
- `unidades/U7/` — MongoDB.
- `unidades/U8/` — SQLite, sincronización y code review.
- `entrega/_historial/` — bundles de los repos anidados U5 y Semana 5.

## Aspectos arquitectónicos destacados
- **Borrado lógico en todas las tablas**: `eliminado BOOLEAN NOT NULL DEFAULT FALSE`. Las vistas `v_*_vigentes` filtran automáticamente.
- **Total de pedido materializado**: `pedido.total` se mantiene con triggers `AFTER STATEMENT` sobre `detalle_pedido` (desnormalizado por performance de lectura).
- **Control de concurrencia**: `sp_crear_pedido` usa `SELECT ... FOR UPDATE` sobre las filas de producto para evitar sobreventa.
- **Índices parciales**: solo indexan filas no eliminadas (`WHERE eliminado = FALSE`).
- **Migración U4 reversible**: `01_migrar_fnbc_transaccional.sql` corre en una transacción y `02_rollback_fnbc.sql` restaura contra una instantánea.
- **Seguridad U5**: mínimo privilegio por columna, `SECURITY DEFINER` acotado y auditoría con logging.
- **Móvil U8**: SQLite `STRICT`, precio en centavos y semáforo de sincronización; la tablet nunca confirma ventas.

## Archivos clave
| Archivo | Propósito |
|---|---|
| `unidades/U1/sql/schema.sql` | ENUMs, 5 tablas, PK/FK/CHECK/UNIQUE, índices |
| `unidades/U1/sql/data.sql` | Datos de carga inicial |
| `unidades/U1/sql/objects.sql` | 4 vistas, `calcular_total_pedido()`, triggers, `sp_crear_pedido` |
| `unidades/U1/sql/queries.sql` | 1 consulta por historia de usuario + 6 analíticas (A–F) |
| `unidades/U1/sql/transacciones.sql` | Escenarios de atomicidad, aislamiento y bloqueos |
| `unidades/U4/sql/01_migrar_fnbc_transaccional.sql` | Migración FNBC reversible |
| `unidades/U5/sql/roles.sql` | Roles y permisos |
| `unidades/U6/scripts/backup_foodstore.ps1` | Respaldo con SHA256 y huella |
| `unidades/U8/food-store/movil/schema_sqlite.sql` | Esquema SQLite |

## Comandos de desarrollo
```bash
# Crear base limpia
createdb foodstore

# Reset completo + carga
psql -d foodstore -f unidades/U1/sql/schema.sql && psql -d foodstore -f unidades/U1/sql/data.sql && psql -d foodstore -f unidades/U1/sql/objects.sql && psql -d foodstore -f unidades/U1/sql/queries.sql

# Correr un solo script
psql -d foodstore -f unidades/U1/sql/schema.sql

# Verificar índices
EXPLAIN ANALYZE SELECT * FROM producto WHERE categoria_id = 2;
```

## Prueba de concurrencia (requiere dos terminales)
```bash
# Terminal A
psql -d foodstore

# Terminal B
psql -d foodstore
```
Seguir los comentarios de las secciones 3 y 4 de `unidades/U1/sql/transacciones.sql`.

## Convenciones a seguir
- **Nunca DELETE físico** — siempre `UPDATE ... SET eliminado = TRUE`.
- **Usar las vistas `v_*_vigentes`** para consultas de lectura.
- **Nuevos pedidos vía `CALL sp_crear_pedido(...)`**.
- **Array JSONB para ítems de pedido**: `[{"producto_id":1,"cantidad":2}]`.
- **Tipos enum**: `rol`, `estado_pedido`, `forma_pago`.
- **Scripts de administración**: no guardar contraseñas en archivos; usar `$env:PGPASSWORD` o `pgpass.conf`.
- **Migraciones**: siempre sobre copia (`foodstore_u4`, `copia_trabajo`) y dentro de una transacción.

## Errores comunes a evitar
- Correr los scripts fuera de orden rompe FKs y triggers.
- Olvidar `eliminado = FALSE` en consultas manuales evade el borrado lógico.
- `data.sql` inserta pedidos manualmente (antes de los triggers); después de `objects.sql`, usar `sp_crear_pedido`.
- Los escenarios de `transacciones.sql` requieren dos sesiones `psql` en vivo.
- No ejecutar `REFRESH MATERIALIZED VIEW CONCURRENTLY` dentro de una transacción.
- No ejecutar `VACUUM FULL` en mantenimiento rutinario.
