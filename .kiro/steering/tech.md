# Stack Tecnológico

## Motor de base de datos
- **PostgreSQL 16+** (sin ORM, sin framework, SQL puro)
- Características usadas: tipos ENUM, `BIGINT GENERATED ALWAYS AS IDENTITY`, `NUMERIC`, `TIMESTAMPTZ`, `JSONB`, triggers `AFTER ... FOR EACH STATEMENT` con tablas de transición (`REFERENCING NEW TABLE AS`), `SELECT ... FOR UPDATE`, funciones PL/pgSQL y procedimientos almacenados.

## Herramientas de cliente
- `psql` (CLI estándar de PostgreSQL) — ejecución de scripts y pruebas interactivas.
- pgAdmin — alternativa gráfica opcional.

## Comandos frecuentes

```bash
# Crear la base de datos
createdb foodstore

# Carga completa (orden obligatorio)
psql -d foodstore -f unidades/U1/sql/schema.sql
psql -d foodstore -f unidades/U1/sql/data.sql
psql -d foodstore -f unidades/U1/sql/objects.sql
psql -d foodstore -f unidades/U1/sql/queries.sql

# Reset completo en una línea
psql -d foodstore -f unidades/U1/sql/schema.sql ; psql -d foodstore -f unidades/U1/sql/data.sql ; psql -d foodstore -f unidades/U1/sql/objects.sql ; psql -d foodstore -f unidades/U1/sql/queries.sql

# Ejecutar un único script
psql -d foodstore -f <archivo>.sql

# Analizar un plan de ejecución
psql -d foodstore -c "EXPLAIN ANALYZE SELECT * FROM producto WHERE categoria_id = 2;"
```

> `transacciones.sql` **no se ejecuta como script completo** — sus secciones 3 y 4 requieren dos sesiones `psql` simultáneas para demostrar aislamiento y bloqueos.

## Pruebas de concurrencia
```bash
# Terminal A
psql -d foodstore

# Terminal B
psql -d foodstore
```
Seguir los comentarios en `transacciones.sql` secciones 3 (aislamiento) y 4 (bloqueos / sobreventa).
