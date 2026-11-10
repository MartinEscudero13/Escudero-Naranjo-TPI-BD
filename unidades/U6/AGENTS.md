# AGENTS.md — Contexto del dominio para agentes IA

> **Propósito:** describir el esquema real y las convenciones de `foodstore` para que un asistente
> de IA entienda el dominio antes de generar o revisar SQL o scripts de administración.
> **Fuente:** esquema extraído del respaldo `foodstore_20261029_121019.dump` (PostgreSQL 18.6) y de
> `sql/metricas.sql` / `sql/validacion_restore.sql`. Si el esquema cambia, actualizar este archivo.

---

## 1. Base de datos

| Parámetro | Valor |
|---|---|
| Motor | PostgreSQL 18.6 (el TP exige 16 o superior) |
| Base principal | `foodstore` (nunca se elimina ni se reemplaza en el simulacro) |
| Base descartable | `foodstore_restore_test` |
| Esquema | `public` |
| Encoding | UTF-8 |
| Entorno de desarrollo | Windows · PowerShell 5.1 |
| Orden de construcción | `unidades/U1/sql/schema.sql` → `data.sql` → `objects.sql` (repo `FoodStore-BD`) |

---

## 2. Tipos enumerados

| Tipo | Valores |
|---|---|
| `estado_pedido` | `PENDIENTE`, `CONFIRMADO`, `TERMINADO`, `CANCELADO` |
| `forma_pago` | `TARJETA`, `TRANSFERENCIA`, `EFECTIVO` |
| `rol` | `ADMIN`, `USUARIO` |

---

## 3. Tablas

Todas las tablas tienen `id bigint` (identidad `GENERATED ALWAYS`), `eliminado boolean DEFAULT false`
(borrado lógico) y `created_at timestamptz DEFAULT now()`.

> **Nota:** el enunciado del TP habla de la tabla `cliente`; en este modelo el equivalente es
> **`usuario`**. En `metricas.sql` esa métrica se llama `cliente_usuario`, pero la tabla real es `usuario`.

### `categoria`
`nombre varchar(80)` (UNIQUE), `descripcion varchar(255)`.

### `usuario`
`nombre varchar(80)`, `apellido varchar(80)`, `mail varchar(120)` (UNIQUE), `celular varchar(30)`,
`contrasena varchar(255)`, `rol rol DEFAULT 'USUARIO'`.

### `producto`
`nombre varchar(120)`, `precio numeric(10,2)`, `descripcion varchar(255)`, `stock integer DEFAULT 0`,
`imagen varchar(255)`, `disponible boolean DEFAULT true`, `categoria_id` → `categoria(id)`.
CHECK: `precio >= 0`, `stock >= 0`.

### `pedido`
`fecha date DEFAULT CURRENT_DATE`, `estado estado_pedido DEFAULT 'PENDIENTE'`,
`total numeric(12,2) DEFAULT 0` (**desnormalizado**), `forma_pago forma_pago`, `usuario_id` → `usuario(id)`.
CHECK: `total >= 0`, `fecha <= created_at::date` (`chk_pedido_fecha_no_futura`).

### `detalle_pedido`
`cantidad integer`, `precio_unitario numeric(10,2)`, `subtotal numeric(12,2)` (calculado por trigger),
`pedido_id` → `pedido(id)`, `producto_id` → `producto(id)`.
UNIQUE `(pedido_id, producto_id)`. CHECK: `cantidad > 0`, `precio_unitario >= 0`, `subtotal >= 0`.

### Claves foráneas (4, todas `ON UPDATE CASCADE ON DELETE RESTRICT`)
`producto.categoria_id`, `pedido.usuario_id`, `detalle_pedido.pedido_id`, `detalle_pedido.producto_id`.

---

## 4. Vistas (4)

Todas filtran el borrado lógico (`eliminado = false`).

| Vista | Descripción |
|---|---|
| `v_categorias_vigentes` | Categorías no eliminadas (`id`, `nombre`, `descripcion`) |
| `v_productos_vigentes` | Productos no eliminados con su categoría no eliminada, incluye `stock` y `disponible` |
| `v_pedidos_resumen` | Pedidos no eliminados con nombre completo del usuario, fecha, estado, forma de pago y total |
| `v_pedido_detalle` | Líneas no eliminadas de cada pedido con el nombre del producto |

---

## 5. Funciones, procedimiento y triggers

### Funciones (5) y procedimiento (1)

| Objeto | Tipo | Qué hace |
|---|---|---|
| `calcular_total_pedido(p_pedido_id)` | función SQL | Suma los `subtotal` no eliminados de un pedido |
| `fn_set_subtotal()` | trigger | Toma `precio_unitario` del producto si viene nulo y calcula `subtotal = cantidad * precio_unitario` |
| `fn_recalcular_total()` | trigger | Recalcula `pedido.total` de los pedidos afectados |
| `fn_validar_stock_detalle()` | trigger | Bloquea la fila del producto y rechaza si no existe, no está disponible o `cantidad > stock` |
| `fn_validar_transicion_estado()` | trigger | Solo permite `PENDIENTE→CONFIRMADO`, `CONFIRMADO→TERMINADO`, `PENDIENTE→CANCELADO`, `CONFIRMADO→CANCELADO` |
| `sp_crear_pedido(p_usuario_id, p_forma_pago, p_items jsonb)` | procedimiento | Crea el pedido y sus detalles en una transacción, valida usuario, cantidades y stock, y descuenta el stock; si algo falla, revierte todo |

`p_items` es un arreglo JSON de objetos `{"producto_id": n, "cantidad": n}`.

### Triggers (5)

| Trigger | Tabla | Momento | Función |
|---|---|---|---|
| `trg_subtotal` | `detalle_pedido` | BEFORE INSERT OR UPDATE (por fila) | `fn_set_subtotal` |
| `trg_validar_stock_detalle` | `detalle_pedido` | BEFORE INSERT OR UPDATE OF cantidad (por fila) | `fn_validar_stock_detalle` |
| `trg_total_ins` | `detalle_pedido` | AFTER INSERT (por sentencia) | `fn_recalcular_total` |
| `trg_total_upd` | `detalle_pedido` | AFTER UPDATE (por sentencia) | `fn_recalcular_total` |
| `trg_validar_transicion_estado` | `pedido` | BEFORE UPDATE OF estado (por fila) | `fn_validar_transicion_estado` |

### Índices adicionales (6, además de PK y UNIQUE)
`ix_categoria_nombre_vigente`, `ix_producto_nombre_vigente`, `ix_usuario_mail_vigente` (parciales,
`WHERE eliminado = false`), `ix_detalle_producto_id`, `ix_pedido_usuario_id`, `ix_producto_categoria_id`.

---

## 6. Convenciones de nombres

- PK: `id` (`bigint`, identidad). FK: `<tabla_padre>_id`.
- Constraints por defecto de PostgreSQL (`<tabla>_pkey`, `<tabla>_<col>_fkey`, `<tabla>_<col>_check`);
  los CHECK con nombre propio usan el prefijo `chk_`.
- Índices adicionales: `ix_<tabla>_<columna>[_vigente]`.
- Funciones: `fn_` para las de trigger y auxiliares; `sp_` para procedimientos de negocio.
- Borrado **lógico**: se marca `eliminado = true`; las vistas `v_*` ya lo filtran.
- Los enums se definen con `CREATE TYPE … AS ENUM`.

---

## 7. Reglas que deben preservarse en cualquier script

Coinciden con lo que validan `metricas.sql` y `validacion_restore.sql`:

1. `pedido.total` debe ser igual a la suma de `detalle_pedido.subtotal` no eliminados de ese pedido
   (`pedidos_descuadrados = 0`, sobre pedidos vigentes).
2. No debe haber productos con `precio < 0` o `stock < 0` (`productos_invalidos = 0`).
3. No debe haber detalles con `cantidad <= 0` o `precio_unitario < 0` (`detalles_invalidos = 0`).
4. **No usar `VACUUM FULL`** en mantenimiento rutinario: toma lock `ACCESS EXCLUSIVE` y reescribe la tabla.
   Se usa `ANALYZE` o `VACUUM` simple, justificado por el diagnóstico previo (≥ 10 tuplas muertas y > 20 %).
5. **No guardar contraseñas en archivos**: `$env:PGPASSWORD` solo en la sesión, o `pgpass.conf`.
6. La restauración se hace **solo** sobre `foodstore_restore_test`; nunca sobre `foodstore`.
7. El respaldo es en formato custom (`pg_dump -Fc`) para poder usar `pg_restore`.

---

## 8. Huella de referencia (`metricas.sql`)

Valores esperados de la base de referencia; el simulacro falla si alguno difiere.

| Métrica | Valor |
|---|---|
| `categoria` / `cliente_usuario` / `producto` / `pedido` / `detalle_pedido` (filas) | 6 / 6 / 11 / 6 / 11 |
| `productos_invalidos` / `detalles_invalidos` / `pedidos_descuadrados` | 0 / 0 / 0 |
| `obj_tablas` / `obj_vistas` / `obj_secuencias` | 5 / 4 / 5 |
| `obj_indices` | 14 (5 PK + 3 UNIQUE + 6 `ix_`) |
| `obj_triggers` / `obj_funciones` | 5 / 6 (5 funciones + 1 procedimiento) |
| `obj_fk` / `obj_enums` | 4 / 3 |
| `obj_check` | 9 (7 propios del esquema + 2 de dominios del catálogo del sistema) |

---

## 9. Scripts de administración (Unidad 6)

| Archivo | Propósito |
|---|---|
| `scripts/backup_foodstore.ps1` | Respaldo `pg_dump -Fc` con fecha y hora, SHA256, huella de métricas y log; falla con código 1 si `pg_dump` falla |
| `scripts/restore_test.ps1` | Simulacro de restauración en `foodstore_restore_test`: mide RTO y RPO, compara la huella y aplica guardas de seguridad |
| `sql/health_check.sql` | Tamaño, conexiones, estado de tablas (tuplas muertas, estadísticas), consultas activas y semáforo general |
| `sql/maintenance.sql` | Revisión de autovacuum y `ANALYZE` / `VACUUM` simple condicional |
| `sql/metricas.sql` | Huella `clave\|valor` para comparar antes y después del respaldo |
| `sql/validacion_restore.sql` | Validaciones post-restauración: conteos, restricciones lógicas, consistencia de totales, objetos y prueba funcional con `ROLLBACK` |
