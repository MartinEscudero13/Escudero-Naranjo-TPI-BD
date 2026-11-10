# Trabajo Práctico — Unidad 7
## NoSQL y nuevas formas de almacenamiento | Food Store

**Tecnicatura Universitaria en Programación — Bases de Datos II**  
**Equipo:** Escudero Martín y Naranjo Lautaro  
**Repositorio de trabajo:** FoodStore-BD — entrega local `Escudero-Naranjo-TP-u7`  
**Fecha de revisión y evidencias:** 5 de noviembre de 2026

**Motores:** PostgreSQL 18.6 (base `foodstore`) · MongoDB 8.0.23 (base `foodstore_nosql`, colección `pedidos`) · mongosh 2.14.1.  
**Datos:** datos ficticios de laboratorio; no se incluyen datos personales reales.

---

## Parte 1 · Modelo documental y migración

### Consigna 1 — Subconjunto, tablas y claves

| Tabla | Rol | PK | FK / restricciones relevantes |
|---|---|---|---|
| `pedido` | Cabecera del pedido | `id` | FK `usuario_id`; `estado` (enum), `forma_pago` (enum), `total NUMERIC(12,2)`, `eliminado` |
| `detalle_pedido` | Líneas del pedido | `id` | FK `pedido_id`, `producto_id`; UNIQUE(`pedido_id`,`producto_id`); `cantidad`, `precio_unitario`, `subtotal`, `eliminado` |
| `usuario` | Cliente | `id` | `mail` UNIQUE; `nombre`, `apellido`, `eliminado` |
| `producto` | Catálogo | `id` | FK `categoria_id`; `nombre`, `precio NUMERIC(10,2)`, `disponible`, `eliminado` |
| `categoria` | Clasificación | `id` | `nombre` UNIQUE; `eliminado` |

**Criterio de selección.** La base fuente tiene 6 pedidos. Se migran los **5 pedidos que cumplen la regla de totales**: 1, 2, 3, 4 y 6. Se excluye el pedido 5 (CANCELADO, total 700.00) porque su única línea está dada de baja lógica y la suma de líneas activas es 0.00: la baja se aplicó antes de crear los triggers. La inconsistencia se documenta en la tabla de verificación y el validador de MongoDB la rechaza (prueba negativa). Así se cumple el mínimo de cinco pedidos **sin alterar importes, cantidades ni estados**. La fuente tiene 11 líneas de detalle; las 10 migradas corresponden a esos cinco pedidos (queda afuera el detalle 9, del pedido 5).

**Esquema de la colección `pedidos` (tipos BSON):**

| Campo | Tipo | Origen / observación |
|---|---|---|
| `pedido_id` | `int` | `pedido.id` original (conservado) |
| `fecha` | `date` | `pedido.fecha` |
| `estado` | `string` | enum: `PENDIENTE`, `CONFIRMADO`, `TERMINADO`, `CANCELADO` |
| `forma_pago` | `string` | enum: `EFECTIVO`, `TARJETA`, `TRANSFERENCIA` |
| `total` | `decimal` | `pedido.total` (precio histórico) |
| `eliminado` | `bool` | baja lógica del pedido |
| `cliente` | objeto embebido | `usuario_id` (int), `nombre`, `apellido`, `mail` (string) |
| `lineas` | arreglo de objetos | `detalle_id` (int), `producto_id` (int), `nombre_producto` (string), `cantidad` (int), `precio_unitario` (decimal), `subtotal` (decimal), `eliminado` (bool) |

Los identificadores de origen se conservan en `pedido_id`, `detalle_id`, `producto_id` y `usuario_id`. `cliente` es un objeto embebido y `lineas` un arreglo de objetos embebidos. Los IDs se modelaron como `int` (32 bits) porque el subconjunto actual entra holgado; el origen es `BIGINT`. Si el sistema superara `2^31-1`, el tipo BSON correcto sería `long`.

### Consigna 2 — Creación y migración

Se ejecutó `use("foodstore_nosql")`, `db.createCollection("pedidos", { validator... })` y `db.pedidos.insertMany([...])` con **5 pedidos y 10 líneas**. El script completo está en `consultas_mongodb.js`.

| pedido_id | fecha | estado | total | eliminado | cliente |
|---:|---|---|---:|---|---|
| 1 | 2026-06-01 | TERMINADO | 8500.00 | false | Juan Pérez |
| 2 | 2026-06-05 | CONFIRMADO | 5300.00 | false | María López |
| 3 | 2026-07-10 | CONFIRMADO | 0.00 | true | Carlos Fernández |
| 4 | 2026-07-15 | TERMINADO | 14400.00 | false | Juan Pérez |
| 6 | 2026-09-22 | PENDIENTE | 8400.00 | false | Juan Pérez |

**Evidencia de la migración** (síntesis; salida completa en `evidencias/mongodb_ejecucion.txt`):

```text
db.pedidos.insertMany(...) → { acknowledged: true, insertedIds: { 0..4 } }
db.pedidos.countDocuments() → 5
```

**Documento completo de ejemplo (pedido 1; síntesis de la salida real de mongosh):**

```js
{ pedido_id: 1, fecha: ISODate("2026-06-01"), estado: "TERMINADO",
  forma_pago: "EFECTIVO", total: Decimal128("8500.00"), eliminado: false,
  cliente: { usuario_id: 2, nombre: "Juan", apellido: "Pérez",
             mail: "juan.perez@mail.com" },
  lineas: [
    { detalle_id: 1, producto_id: 1, nombre_producto: "Muzzarella",
      cantidad: 2, precio_unitario: Decimal128("3200.00"),
      subtotal: Decimal128("6400.00"), eliminado: false },
    { detalle_id: 2, producto_id: 4, nombre_producto: "Carne",
      cantidad: 3, precio_unitario: Decimal128("700.00"),
      subtotal: Decimal128("2100.00"), eliminado: false } ] }
```

### Consigna 3 — Reglas de integridad y justificación del embedding

| # | Regla | PostgreSQL | MongoDB |
|---|---|---|---|
| 1 | **Consistencia de totales:** `total = Σ subtotal` de líneas activas (`eliminado = false`) | `calcular_total_pedido()` + `fn_recalcular_total()` (triggers AFTER STATEMENT) | Validador `$expr` sobre las líneas activas; la prueba negativa rechaza el pedido 5 |
| 2 | **Precio histórico conservado:** `precio_unitario` queda copiado en la línea y no se recalcula desde el catálogo | `fn_set_subtotal()` completa el precio solo si llega `NULL` y calcula `subtotal`; el valor queda almacenado en el detalle y un cambio posterior de `producto.precio` no lo toca | Se copia en la migración; el validador exige `decimal`. La inmutabilidad frente a un `UPDATE` explícito de `precio_unitario` depende de la aplicación en ambos motores: el trigger de PostgreSQL no bloquea ese cambio |
| 3 | **Identidad de origen** | PK y UNIQUE en `pedido.id` / `detalle_pedido.id` | Índices únicos en `pedido_id` y `lineas.detalle_id` |

**Verificación en laboratorio.** El detalle 1 conserva `precio_unitario = 3200.00`; el detalle 10, creado después de la actualización de precio de HU-PROD-03, registró 3300.00. Cada línea conserva el precio del momento de la compra. En la prueba controlada, el detalle recién insertado tomó precio 900.00 y, tras actualizar el producto a 1500.00, siguió en 900.00 (transacción revertida). El pedido 3 tiene total 0.00 porque sus dos líneas están eliminadas; el pedido 6 tiene 8400.00 = 6600.00 + 1800.00.

**Embedding vs. referencias.** `cliente` y `lineas` se embeben porque el acceso dominante es **leer el pedido completo**: un `findOne` devuelve pedido, cliente y líneas, mientras que en PostgreSQL se requieren tres tablas (`pedido`, `detalle_pedido`, `producto`). Además, el embedding conserva el snapshot histórico (nombre y precio del producto al momento de la compra). El catálogo (`producto`) y los usuarios siguen en PostgreSQL como fuente de verdad; MongoDB almacena el snapshot del pedido, no el catálogo. Mantener colecciones separadas obligaría a `$lookup` y no garantizaría la inmutabilidad del precio.

---

## Parte 2 · Consultas y verificación

### Consigna 4 — Consultas MongoDB

**a) Todos los pedidos (id, estado y baja lógica).**

```js
db.pedidos.find({}, { pedido_id: 1, estado: 1, eliminado: 1, _id: 0 })
          .sort({ pedido_id: 1 })
```

| pedido_id | estado | eliminado |
|---:|---|---|
| 1 | TERMINADO | false |
| 2 | CONFIRMADO | false |
| 3 | CONFIRMADO | true |
| 4 | TERMINADO | false |
| 6 | PENDIENTE | false |

**b) Pedidos en estado `TERMINADO` (activos).**

```js
db.pedidos.find({ estado: "TERMINADO", eliminado: false },
                { pedido_id: 1, estado: 1, total: 1, _id: 0 })
```

| pedido_id | estado | total |
|---:|---|---:|
| 1 | TERMINADO | 8500.00 |
| 4 | TERMINADO | 14400.00 |

**c) Pedidos activos que contienen `Coca-Cola 1.5L` (`producto_id = 7`).**

```js
db.pedidos.find({
  eliminado: false,
  lineas: { $elemMatch: { producto_id: NumberInt(7), eliminado: false } }
}, { pedido_id: 1, estado: 1, _id: 0 })
```

| pedido_id | estado |
|---:|---|
| 2 | CONFIRMADO |
| 4 | TERMINADO |
| 6 | PENDIENTE |

`$elemMatch` exige que **el mismo elemento** del arreglo cumpla `producto_id = 7` y `eliminado = false`; así no se mezclan líneas distintas. Se usa `producto_id` (clave estable) y no el nombre, que es un snapshot histórico.

**d) Pedidos activos con total superior a `$8.000`.**

```js
db.pedidos.find({ total: { $gt: NumberDecimal("8000.00") }, eliminado: false },
                { pedido_id: 1, total: 1, estado: 1, _id: 0 })
```

| pedido_id | total | estado |
|---:|---:|---|
| 1 | 8500.00 | TERMINADO |
| 4 | 14400.00 | TERMINADO |
| 6 | 8400.00 | PENDIENTE |

**Justificación del umbral.** El umbral de **$8.000** se eligió en el valle entre **$5.300** y **$8.400**: separa los tres pedidos de mayor valor (1: 8500.00; 4: 14400.00; 6: 8400.00) de los dos menores (2: 5300.00; 3: 0.00). El promedio simple de los 5 documentos es **$7.320**, pero incluye el pedido 3, que está cancelado y vale 0; el promedio de los 4 pedidos activos es **$9.150**. Por eso el criterio es el corte por valor —pedidos de alto valor— y no el promedio.

### Consigna 5 — Equivalentes en PostgreSQL y comparación

**Equivalente a b) — estado `TERMINADO`:**

```sql
SELECT p.id AS pedido_id, p.estado, p.total
FROM pedido p
WHERE p.estado = 'TERMINADO' AND p.eliminado = FALSE
ORDER BY p.id;
```

**Equivalente a c) — producto `Coca-Cola 1.5L` (`producto_id = 7`):**

```sql
SELECT DISTINCT p.id AS pedido_id, p.estado, pr.nombre AS producto
FROM pedido p
JOIN detalle_pedido dp ON dp.pedido_id = p.id
JOIN producto pr       ON pr.id = dp.producto_id
WHERE dp.producto_id = 7
  AND p.eliminado  = FALSE
  AND dp.eliminado = FALSE
ORDER BY p.id;
```

Se usa `producto_id` (clave estable) en ambos motores y no se filtra `pr.eliminado`: el pedido es histórico y debe sobrevivir a una baja posterior del producto. Si se quisiera la semántica “producto vigente”, habría que agregar `pr.eliminado = FALSE` y también el estado actual del producto en el documento; no es el caso de esta comparación.

**Tabla de verificación:**

| Consulta | Cantidad en PostgreSQL | Cantidad en MongoDB | Coinciden los IDs |
|---|---:|---:|---|
| Estado seleccionado: `TERMINADO` | 2 | 2 | **Sí** (1 y 4) |
| Producto seleccionado: `Coca-Cola 1.5L` | 3 | 3 | **Sí** (2, 4 y 6) |

**Análisis de diferencias.** No se detectaron diferencias. La coincidencia se explica porque: (1) la migración respetó los `id` originales como `pedido_id`, `detalle_id`, `producto_id` y `usuario_id`; (2) ambos motores filtran la baja lógica en el pedido y en la línea (`p.eliminado`/`dp.eliminado` en PostgreSQL, `eliminado` y `lineas.eliminado` en MongoDB); (3) la consulta de producto usa `producto_id = 7` en ambos motores, de modo que un renombre del catálogo no altera el resultado; y (4) no se filtra `pr.eliminado` en PostgreSQL porque la pregunta es histórica: si el producto se diera de baja, el pedido que ya lo contenía debe seguir apareciendo, igual que el snapshot embebido en MongoDB. La única asimetría posible sería responder “productos vigentes”, que exigiría agregar el estado actual del producto también en el documento; se documenta y se descarta por no ser el alcance de la consigna.

---

## Parte 3 · Evaluación de la tecnología e IA

### Consigna 6 — Consulta a herramienta de IA

**Herramienta:** asistente de IA del entorno de desarrollo (OpenCode, modelo DeepSeek V4.1 Flash). **Consulta:** 2026-11-05. Se conserva el extracto de las dos afirmaciones que se contrastan (A y B) y una nota de contexto (C); el resto de la respuesta se sintetiza (no se transcribe la conversación completa).

**Prompt utilizado:**

> *"Tenemos una base PostgreSQL llamada Food Store con un modelo normalizado: `pedido`, `detalle_pedido` (con `precio_unitario` histórico), `usuario` y `producto`. Los pedidos se consultan frecuentemente completos (pedido + líneas + datos del cliente). Necesitamos conservar la coherencia entre cantidades y precios (el precio de compra no debe cambiar si el catálogo se actualiza). ¿Conviene mantener PostgreSQL, migrar a MongoDB o combinar ambos? Comparar en términos de modelo de datos, acceso a pedidos completos y garantía de consistencia."*

**Respuesta de la IA (extracto):**

> **A.** *"MongoDB es más eficiente para leer pedidos completos porque no requiere JOINs: el pedido, sus líneas y el cliente se leen en un solo documento. La ganancia principal es la reducción de round-trips, no necesariamente una única operación de disco."*
>
> **B.** *"PostgreSQL garantiza integridad referencial mediante FOREIGN KEY y transacciones ACID, lo que hace más difícil que un precio se actualice retroactivamente; en MongoDB esa garantía debe implementarse manualmente en la aplicación."*
>
> **C.** *"El precio histórico se conserva en ambos modelos si se copia en la línea; la diferencia es que PostgreSQL normaliza el catálogo y MongoDB duplica el snapshot."*

### Consigna 7 — Contraste de afirmaciones y conclusión

**Contraste de A.** La documentación oficial de MongoDB (*Embedded Data Models*, https://www.mongodb.com/docs/manual/data-modeling/embedding/) confirma que el embedding reduce las operaciones de lectura de documentos anidados. En el laboratorio, `db.pedidos.findOne({ pedido_id: 1 })` devuelve el pedido completo (cliente + líneas) en una sola lectura; en PostgreSQL se requiere el JOIN de tres tablas (`pedido ⋈ detalle_pedido ⋈ producto`). La afirmación es **correcta en lo esencial**, pero **imprecisa en "una sola operación de disco"**: un documento puede abarcar varias páginas y la ganancia real es la reducción de JOINs y round-trips, no un único I/O. Contrapunto: el embedding duplica datos del cliente y del producto; actualizar datos compartidos exige transacciones multidocumento y puede introducir anomalías, lo que refuerza la conveniencia de mantener PostgreSQL como fuente de verdad.

**Contraste de B.** El esquema real (`\d pedido`, `\d detalle_pedido`, `\d usuario`, `\d producto`) muestra FKs, CHECKs, UNIQUEs y triggers. `fn_set_subtotal()` completa `precio_unitario` solo si llega `NULL` y calcula `subtotal`; `fn_recalcular_total()` mantiene `total = Σ subtotal` de líneas activas cuando cambian las líneas. La prueba de laboratorio confirma el snapshot: el detalle insertado tomó 900.00 y, tras cambiar el producto a 1500.00, conservó 900.00. Ahora bien, **ese congelamiento no es una garantía exclusiva de PostgreSQL**: se debe a que el precio se copia en la línea, y en MongoDB el precio embebido se comporta igual; en ambos motores un `UPDATE` explícito de `precio_unitario` no está bloqueado por el trigger/validador. La ventaja real de PostgreSQL es la **integridad referencial declarativa** (FK, CHECK, UNIQUE) y la consistencia multi-tabla dentro de una transacción ACID. MongoDB 8.x sí ofrece transacciones multidocumento desde 4.0 y validación `$jsonSchema` + `$expr` —de hecho, su validador rechaza un `total` inconsistente en cada escritura del documento—, pero no tiene FKs ni triggers nativos. La afirmación es **correcta en lo esencial**, pero **imprecisa al atribuir el congelamiento del precio a las FKs/ACID**.

**Conclusión.** Conviene **mantener PostgreSQL como sistema principal** para Food Store. Dos criterios técnicos lo justifican. Primero, la **integridad declarativa y transaccional para una operación multi-tabla**: FKs, CHECKs, UNIQUEs, triggers y ACID concentran las reglas en el motor y evitan que un pedido, su cliente o su catálogo queden desacoplados; el total se mantiene con triggers sobre `detalle_pedido` cuando cambian las líneas, y el catálogo es la única fuente de verdad. Replicar eso en MongoDB exige validador, índices y lógica de aplicación, con mayor superficie de error. Segundo, la **ausencia de redundancia y el soporte analítico**: el modelo normalizado evita duplicar cliente y producto y ya soporta las consultas analíticas del sistema (totales por período, ranking de productos, control de stock). MongoDB es adecuado como **proyección de lectura** del pedido completo si el volumen de lecturas concurrentes supera la capacidad del servidor relacional, escenario que el Food Store actual no enfrenta. La combinación sería PostgreSQL como fuente de verdad y MongoDB como proyección de lectura, no como reemplazo.

---

## Evidencias y reproducibilidad

| Archivo | Contenido |
|---|---|
| `consultas_mongodb.js` | creación de base/colección, validador, índices, `insertMany` y consultas a–d |
| `consultas_postgresql.sql` | esquema, extracto de la fuente, consistencia de totales, b/c y prueba de precio |
| `evidencias/mongodb_ejecucion.txt` | salida real de MongoDB 8.0.23 / mongosh 2.14.1 |
| `evidencias/postgresql_ejecucion.txt` | salida real de PostgreSQL 18.6 / psql |
| `evidencias/ia_consulta.txt` | prompt, herramienta, fecha y extracto de la respuesta de IA |

**Prerrequisito de la fuente.** El estado de PostgreSQL que se compara se construyó con `schema.sql` → `data.sql` → `objects.sql` → `queries.sql`. `queries.sql` actualiza el precio del producto 1 a 3300.00, crea el pedido 6 con `sp_crear_pedido` (8400.00, con la fecha del día de ejecución) y da de baja el pedido 3 con sus líneas (total 0.00). Sin ese paso, la fuente tiene 5 pedidos y 9 líneas. Las consultas b/c/d no dependen de la fecha del pedido 6.

**Comandos de reproducción:**

```bash
psql -U postgres -d foodstore -f unidades/U1/sql/schema.sql
psql -U postgres -d foodstore -f unidades/U1/sql/data.sql
psql -U postgres -d foodstore -f unidades/U1/sql/objects.sql
psql -U postgres -d foodstore -f unidades/U1/sql/queries.sql
psql -U postgres -d foodstore -f consultas_postgresql.sql

mongosh "mongodb://127.0.0.1:27017/foodstore_nosql?directConnection=true" --file consultas_mongodb.js
```
