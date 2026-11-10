# Estructura del Proyecto

Repositorio organizado por unidad: `unidades/U1` a `unidades/U8`, más `entrega/` con el índice, el informe técnico, la DUIA y el checklist. La base relacional canónica vive en `unidades/U1/sql/`.

## Archivos SQL (orden de ejecución)

| # | Archivo | Contenido |
|---|---------|-----------|
| 1 | `unidades/U1/sql/schema.sql` | ENUMs (`rol`, `estado_pedido`, `forma_pago`), 5 tablas, PK/FK/UNIQUE/CHECK, índices normales e índices parciales (`WHERE eliminado = FALSE`) |
| 2 | `unidades/U1/sql/data.sql` | Seed de datos de ejemplo — categorías, productos, usuarios y pedidos cargados directamente (sin triggers activos aún) |
| 3 | `unidades/U1/sql/objects.sql` | 4 vistas, función `calcular_total_pedido()`, triggers `trg_subtotal` / `trg_total_ins` / `trg_total_upd`, procedimiento `sp_crear_pedido` |
| 4 | `queries.sql` | Una consulta por historia de usuario (épicas 1–4) + 6 consultas analíticas (A–F, F con HAVING) |
| — | `transacciones.sql` | Escenarios de prueba: atomicidad, COMMIT/ROLLBACK manual, aislamiento (`READ COMMITTED` vs `SERIALIZABLE`), bloqueos (`FOR UPDATE`) |

## Tablas principales

```
categoria
  └─< producto (categoria_id FK)
        └─< detalle_pedido (producto_id FK)
usuario
  └─< pedido (usuario_id FK)
        └─< detalle_pedido (pedido_id FK)
```

Todas las tablas tienen `eliminado BOOLEAN NOT NULL DEFAULT FALSE` y `created_at TIMESTAMPTZ`.

## Vistas

| Vista | Descripción |
|-------|-------------|
| `v_categorias_vigentes` | Categorías con `eliminado = FALSE` |
| `v_productos_vigentes` | Productos vigentes con nombre de categoría |
| `v_pedidos_resumen` | Pedidos vigentes con nombre de usuario |
| `v_pedido_detalle` | Detalles vigentes con nombre de producto |

## Convenciones de código SQL

- Palabras clave SQL en **MAYÚSCULAS** (`SELECT`, `INSERT`, `CREATE TABLE`, etc.).
- Nombres de objetos (tablas, columnas, funciones) en **snake_case** minúsculas.
- Prefijos: `v_` para vistas, `fn_` para funciones de trigger, `sp_` para procedimientos, `trg_` para triggers, `ix_` para índices.
- Comentarios en español con `--`.
- Cada script lleva encabezado con autores, nombre y propósito.
- Nunca usar `DELETE` — siempre `UPDATE ... SET eliminado = TRUE`.
- Consultas de lectura siempre a través de las vistas `v_*_vigentes` o con filtro explícito `eliminado = FALSE`.
- Nuevos pedidos siempre mediante `CALL sp_crear_pedido(usuario_id, forma_pago, items_jsonb)`.
