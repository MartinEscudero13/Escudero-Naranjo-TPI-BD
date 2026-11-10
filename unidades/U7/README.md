# Food Store — TP Unidad 7: NoSQL

**Equipo:** Escudero Martín y Naranjo Lautaro  
**Asignatura:** Bases de Datos II — Tecnicatura Universitaria en Programación  
**Repositorio de trabajo:** FoodStore-BD — entrega local `Escudero-Naranjo-TP-u7`

## Contenido de la entrega

```
Escudero-Naranjo-TP-u7/
├── Escudero-Naranjo-TP-u7.pdf               # Informe final (4 páginas)
├── Escudero-Naranjo-TP-u7.docx              # Versión editable del informe (mismo diseño)
├── consultas_mongodb.js                     # Creación, validador, índices, insertMany y consultas a–d
├── consultas_postgresql.sql                 # Esquema, extracto, consistencia, b/c y prueba de precio
├── README.md                                # Este archivo
└── evidencias/
    ├── mongodb_ejecucion.txt                # Salida real de MongoDB 8.0.23 / mongosh 2.14.1
    ├── postgresql_ejecucion.txt             # Salida real de PostgreSQL 18.6 / psql
    └── ia_consulta.txt                      # Prompt, herramienta y extracto de la respuesta de IA
```

## Resumen del trabajo

### Parte 1 — Modelo y migración

- **Base documental:** `foodstore_nosql`, colección `pedidos`.
- **Documentos migrados:** **5 pedidos** (ids 1, 2, 3, 4 y 6) con **10 líneas**.
- **Criterio de selección:** se migran los pedidos que cumplen la regla `total = Σ subtotal` de líneas activas. Se excluye el pedido 5 (CANCELADO, total 700.00) porque en la fuente su única línea está dada de baja lógica y la suma activa es 0.00; la baja se aplicó antes de crear los triggers. La inconsistencia se documenta y el validador de MongoDB la rechaza (prueba negativa).
- **Modelo:** `cliente` y `lineas` embebidos para leer el pedido completo en una sola operación y conservar el snapshot histórico (nombre y precio del producto).
- **Integridad:** validador `$jsonSchema` + `$expr` (total = suma de líneas activas), índices únicos en `pedido_id` y `lineas.detalle_id`, e índices de apoyo por estado, producto y total.

### Parte 2 — Consultas

- **4 consultas MongoDB** ejecutadas: todos los pedidos, filtro por `TERMINADO`, búsqueda de `Coca-Cola 1.5L` en el arreglo de líneas y total > $8.000 (umbral justificado por el corte de valor entre $5.300 y $8.400).
- **2 consultas PostgreSQL** equivalentes (b y c). La consulta c usa `producto_id = 7` y no filtra `pr.eliminado`, para que sea estrictamente equivalente al `$elemMatch` de MongoDB.
- **Resultado:** coinciden cantidad e IDs en ambos motores — estado `TERMINADO`: 2 (1 y 4); producto `Coca-Cola 1.5L`: 3 (2, 4 y 6).

### Parte 3 — Evaluación

- **Conclusión:** mantener PostgreSQL como sistema principal.
- **Criterios:** integridad declarativa y transaccional (FK, CHECK, triggers, ACID) y ausencia de redundancia con soporte analítico.
- **IA:** consulta a OpenCode / DeepSeek V4.1 Flash (2026-11-05); dos afirmaciones contrastadas con documentación oficial y resultados del laboratorio (incluida la prueba de congelamiento de precio histórico); extracto en `evidencias/ia_consulta.txt`.

## Cómo ejecutar

### Requisitos previos de la fuente (PostgreSQL)

`consultas_postgresql.sql` se ejecuta contra la base `foodstore` del proyecto, que debe estar construida en este orden:

```bash
psql -U postgres -d foodstore -f unidades/U1/sql/schema.sql
psql -U postgres -d foodstore -f unidades/U1/sql/data.sql
psql -U postgres -d foodstore -f unidades/U1/sql/objects.sql
psql -U postgres -d foodstore -f unidades/U1/sql/queries.sql
```

`queries.sql` es el que deja la fuente en el estado que se compara: actualiza el precio del producto 1 a 3300.00, crea el pedido 6 con `sp_crear_pedido` (8400.00) y da de baja el pedido 3 con sus líneas (total 0.00). Sin ese paso, la fuente tiene 5 pedidos y 9 líneas y el pedido 6 no existe. Las consultas b/c/d del TP no dependen de la fecha del pedido 6.

### MongoDB

```bash
mongosh "mongodb://127.0.0.1:27017/foodstore_nosql?directConnection=true" --file consultas_mongodb.js
```

El script elimina y recrea la colección para ser idempotente en el laboratorio.

### PostgreSQL

```bash
psql -U postgres -d foodstore -f consultas_postgresql.sql
```

La prueba de precio se ejecuta dentro de `BEGIN ... ROLLBACK`: no modifica datos.

## Notas

- Los datos son ficticios y corresponden al entorno de laboratorio; no se incluyen datos personales reales.
- El informe final se entrega en `Escudero-Naranjo-TP-u7.pdf`; el código se adjunta por separado.
- `Escudero-Naranjo-TP-u7.docx` es la versión editable del mismo informe, con el mismo diseño; no reemplaza al PDF de entrega.
- **Revisión 2026-11-05:** se corrigió la justificación del umbral de la consulta d), se documentó la herramienta de IA con un extracto de la respuesta, se ajustó la consulta c) de PostgreSQL para que sea estrictamente equivalente a MongoDB, se agregó el prerrequisito de la fuente y se regeneraron las evidencias con MongoDB 8.0.23 y PostgreSQL 18.6.
