# Auditoría SDD final — TP Unidad 7 (Food Store / NoSQL)

**Método:** Spec-Driven Development. La especificación es el PDF del enunciado; cada requisito se traza a un artefacto y a una evidencia verificable.
**Spec:** `BDII_Unidad7_TP_FoodStore_NoSQL.pdf` (3 páginas, 7 consignas + condiciones de entrega + criterios).
**Artefactos auditados:** `consultas_mongodb.js`, `consultas_postgresql.sql`, `docs/informe_u7.md`, `Escudero-Naranjo-TP-u7.pdf`, `evidencias/mongodb_ejecucion.txt`, `evidencias/postgresql_ejecucion.txt`, `README.md`.
**Fecha de auditoría:** 2026-11-02; revisión y evidencias: 2026-11-05.
**Regla:** un requisito solo se marca **Cumple** si existe evidencia independiente del propio artefacto (salida real de ejecución, DDL, consulta al motor, PDF generado).

---

## 1. Veredicto

**Cumple los 27 requisitos verificables del PDF.** La revisión 2026-11-05 corrigió seis observaciones técnicas y una de presentación; no quedan incumplimientos formales.

La versión inicial tenía cuatro brechas: (1) solo 4 pedidos migrados frente al mínimo de 5; (2) no existía el PDF de entrega; (3) evidencias inconsistentes (`Decimal128` vs `double`, sin salida de `insertMany`); (4) correspondencia con Food Store no verificable (sin DDL). Todas fueron cerradas y verificadas contra los motores reales:

- **5 pedidos migrados** (ids 1, 2, 3, 4 y 6) con **10 líneas**. El pedido 5 se excluye con una razón de calidad de datos documentada y demostrada: su total (700.00) no coincide con la suma de líneas activas (0.00) en la fuente. El validador de MongoDB lo rechaza en una prueba negativa.
- **PDF de 4 páginas** (`Escudero-Naranjo-TP-u7.pdf`), dentro del límite de 5.
- **Evidencias reales y consistentes**: MongoDB 8.0.23 / mongosh 2.14.1 y PostgreSQL 18.6 / psql, con `insertMany`, `countDocuments`, documento completo, consultas, índices, DDL, triggers y prueba de congelamiento de precio.
- **Correspondencia con Food Store**: DDL real de `pedido`, `detalle_pedido`, `usuario`, `producto` y `categoria`, extracto de la fuente y tabla de consistencia de totales.

**Puntaje estimado:** **92–97 / 100**. La evidencia de IA ahora es trazable y la comparación b/c quedó estrictamente equivalente entre motores.

---

## 2. Matriz de trazabilidad (spec → artefacto → evidencia → estado)

Leyenda: ✅ Cumple · 🟡 Parcial · ❌ No cumple.

| ID | Requisito del PDF | Artefacto | Evidencia verificada | Estado |
|---|---|---|---|---|
| R01 | C1: seleccionar el subconjunto «pedidos y detalle de pedidos» | `informe_u7.md` §C1 | Tabla de tablas y claves | ✅ |
| R02 | C1: identificar tablas y claves de PostgreSQL | `informe_u7.md` §C1 + `consultas_postgresql.sql` | `\d pedido`, `\d detalle_pedido`, `\d usuario`, `\d producto`, `\d categoria` | ✅ |
| R03 | C1: esquema con campos, objetos embebidos, arreglos e identificadores conservados | `informe_u7.md` §C1 | Tabla de esquema BSON + documento completo | ✅ |
| R04 | C2: crear la base y la colección en MongoDB | `consultas_mongodb.js` | `use("foodstore_nosql")` + `createCollection("pedidos", …)` | ✅ |
| R05 | C2: migrar **un mínimo de cinco** pedidos con líneas y cliente | `consultas_mongodb.js` | `insertMany` de 5 pedidos; `countDocuments()` = 5 | ✅ |
| R06 | C2: incluir fecha, estado, cliente, productos, cantidades y precios históricos | `consultas_mongodb.js` | Documento completo del pedido 1 + tabla de migración | ✅ |
| R07 | Condiciones: conservar identificadores de origen y respetar importes, cantidades y estados | `consultas_mongodb.js` + `consultas_postgresql.sql` | Extracto de la fuente y migración con `pedido_id`, `detalle_id`, `producto_id`, `usuario_id` | ✅ |
| R08 | C3: indicar dos reglas de integridad a conservar | `informe_u7.md` §C3 | Tabla de reglas 1 y 2 (+ regla adicional de identidad) | ✅ |
| R09 | C3: justificar qué se embebe vs. colecciones separadas | `informe_u7.md` §C3 | Párrafo «Embedding vs. referencias» | ✅ |
| R10 | C4a: todos los pedidos con id y estado | `consultas_mongodb.js` | Salida real: 5 pedidos | ✅ |
| R11 | C4b: filtrar por un estado existente | `consultas_mongodb.js` | `TERMINADO` → 1 y 4 | ✅ |
| R12 | C4c: buscar un producto dentro del arreglo de líneas | `consultas_mongodb.js` | `$elemMatch` con `producto_id = 7` → 2, 4 y 6 | ✅ |
| R13 | C4d: total > umbral elegido + justificar el umbral | `consultas_mongodb.js` + `informe_u7.md` | `$gt: 8000.00` → 1, 4 y 6; corte por valor entre $5.300 y $8.400; promedio simple $7.320 y de activos $9.150 | ✅ |
| R14 | C5: equivalentes en PostgreSQL de b) y c) | `consultas_postgresql.sql` | Consultas ejecutadas con salida real | ✅ |
| R15 | C5: tabla comparativa con cantidad e IDs | `informe_u7.md` §C5 | 2/2 (1 y 4) y 3/3 (2, 4 y 6) | ✅ |
| R16 | C5: explicar diferencias y corregir modelo/consulta si corresponde | `informe_u7.md` §C5 | Análisis de diferencias + `eliminado` y `producto_id` en el modelo | ✅ |
| R17 | C6: prompt de IA menciona modelo actual, acceso frecuente a pedidos completos y coherencia de cantidades/precios | `informe_u7.md` §C6 | Prompt transcripto | ✅ |
| R18 | C7: contrastar **dos** afirmaciones con documentación oficial o laboratorio | `informe_u7.md` §C7 + `evidencias/ia_consulta.txt` | Herramienta y fecha documentadas; A: docs + `findOne`; B: DDL + triggers + prueba de precio; se aclara que el congelamiento es simétrico entre motores | ✅ |
| R19 | C7: conclusión de **hasta 200 palabras** | `informe_u7.md` §C7 | **166 palabras** (verificado) | ✅ |
| R20 | C7: indicar mantener/migrar/combinar + **≥ 2 criterios técnicos** | `informe_u7.md` §C7 | PostgreSQL principal + integridad y no redundancia + caché MongoDB | ✅ |
| R21 | Entrega: **un único PDF de hasta 5 páginas** (sin contar código) | `Escudero-Naranjo-TP-u7.pdf` | **4 páginas** (verificado con `pypdf`) | ✅ |
| R22 | Entrega: adjuntar `consultas_mongodb.js` y `consultas_postgresql.sql` | Raíz del repo | Ambos archivos ejecutables | ✅ |
| R23 | Entrega: evidencias de la colección y de las consultas | `evidencias/*.txt` | `insertMany`, `countDocuments`, documento completo, a–d, índices, DDL, b/c, triggers y prueba de precio | ✅ |
| R24 | Entrega: sin imágenes decorativas, transcripciones extensas ni datos personales reales | Todo el repo | Sin imágenes; extracto breve de IA + síntesis; datos ficticios declarados | ✅ |
| R25 | Entrega: identificar integrantes y repositorio de trabajo | `informe_u7.md` / `README.md` | Equipo y repositorio local `FoodStore-BD` — entrega `Escudero-Naranjo-TP-u7`; la modalidad no exige URL pública | ✅ |
| R26 | Condiciones: no migrar toda la base, no Redis/Neo4j, no clúster | Todo el repo | Alcance respetado | ✅ |
| R27 | Condiciones: contrastar propuestas de IA con ejecución real y documentación | `informe_u7.md` §C7 + `evidencias/ia_consulta.txt` | Docs oficiales + laboratorio reproducible + extracto de la respuesta | ✅ |

**Resumen:** **27 ✅ · 0 🟡 · 0 ❌.**

---

## 3. Verificaciones objetivas ejecutadas

| Verificación | Resultado | Estado |
|---|---|---|
| Pedidos migrados | 5 (ids 1, 2, 3, 4 y 6) ≥ 5 | ✅ |
| Líneas migradas | 10 | ✅ |
| `insertMany` | `acknowledged: true`, 5 `insertedIds` | ✅ |
| `countDocuments()` | 5 | ✅ |
| Tipos declarados vs. insertados | `NumberInt` / `NumberDecimal` ↔ `Decimal128` | ✅ |
| `eliminado` en pedido y líneas | Presente y filtrado en b/c | ✅ |
| Validador de totales | Acepta los 5 pedidos; rechaza el pedido 5 inconsistente | ✅ |
| Índices únicos | `pedido_id` y `lineas.detalle_id` | ✅ |
| Consulta b: PG vs. Mongo | 2 / 2; IDs 1 y 4 | ✅ |
| Consulta c: PG vs. Mongo | 3 / 3; IDs 2, 4 y 6 | ✅ |
| Suma de subtotales vs. total (5 pedidos migrados) | 8500 / 5300 / 0 / 14400 / 8400 | ✅ |
| Consistencia de la fuente | Pedido 5: total 700.00 vs. suma activa 0.00 (excluido y documentado) | ✅ |
| Congelamiento de precio | Producto 8: 900.00 → 1500.00; el detalle insertado permanece 900.00 | ✅ |
| Precio histórico real | Detalle 10: 3300.00; detalle 1: 3200.00 | ✅ |
| DDL de las 5 tablas | `\d` completo en evidencia (`pedido`, `detalle_pedido`, `usuario`, `producto`, `categoria`) | ✅ |
| Triggers y funciones | `trg_subtotal`, `trg_total_ins`, `trg_total_upd`, `fn_set_subtotal`, `fn_recalcular_total` | ✅ |
| PDF de entrega | 4 páginas (verificado con `pypdf`) | ✅ |
| Palabras de la conclusión | 166 (verificado) | ✅ |
| Imágenes decorativas / transcripciones extensas | Ninguna | ✅ |
| Datos personales reales | No; datos ficticios declarados | ✅ |
| Reproducibilidad | Requiere `schema.sql` → `data.sql` → `objects.sql` → `queries.sql`; documentado en README e informe | ✅ |

---

## 4. Correspondencia con los criterios de evaluación

| Criterio del PDF | Puntos | Cómo se cubre |
|---|---:|---|
| Modelo documental y correspondencia con Food Store; migración | 35 | DDL real, 5 pedidos, 10 líneas, esquema BSON, embedding justificado, reglas de integridad y validador |
| Consultas ejecutadas y comparación verificable con PostgreSQL | 40 | 4 consultas MongoDB + 2 PostgreSQL, salidas reales, tabla 2/2 y 3/3, análisis de diferencias |
| Contraste de recomendaciones de IA y fundamentación técnica | 20 | Prompt completo, 2 afirmaciones, herramienta/fecha/extracto, docs oficiales, triggers y prueba de precio, conclusión de 166 palabras con 2 criterios |
| Presentación, claridad y evidencias completas | 5 | PDF de 4 páginas con diseño, tablas, evidencias reales, comandos de reproducción |

---

## 5. Observaciones residuales (no son incumplimientos)

1. **Herramienta de IA: cerrado.** El informe identifica la herramienta (OpenCode / DeepSeek V4.1 Flash), la fecha de consulta (2026-11-05) y conserva un extracto de la respuesta en `evidencias/ia_consulta.txt`.
2. **URL del repositorio: cerrado.** La modalidad de cursada no exige repositorio público ni URL. El informe identifica el equipo y el repositorio de trabajo `FoodStore-BD` como entrega local `Escudero-Naranjo-TP-u7`, que es la forma correcta para esta modalidad según el enunciado («cuando corresponda a la modalidad de cursada»). No hay acción pendiente.
3. **Exclusión del pedido 5:** es una decisión de calidad de datos, no un intento de evitar el mínimo. Está demostrada con la tabla de consistencia y la prueba negativa del validador. Si la cátedra prefiere migrar los 6 pedidos, habría que relajar la regla de totales o corregir el total del pedido 5 en la fuente.
4. **Inmutabilidad del precio:** el validador de MongoDB no impide un `update` futuro de `precio_unitario`; PostgreSQL tampoco lo impide con el trigger. El informe ahora lo presenta como una simetría (el snapshot se conserva en ambos) y no como una ventaja exclusiva de PostgreSQL.
5. **Nombre histórico vs. nombre actual:** la consulta c usa `producto_id` para una equivalencia estricta; el `nombre_producto` es un snapshot histórico. El informe documenta el trade-off.
6. **Estilo de comentarios:** los scripts usan comentarios breves y uniformes. Se normalizaron para evitar la mezcla de banners extensos con notas sueltas; no se alteró ninguna consulta, dato ni regla.

---

## 6. Conclusión de la auditoría

**El trabajo cumple los 27 requisitos verificables del PDF.** La versión final corrige las cuatro brechas de la auditoría inicial, agrega evidencia real de ambos motores, demuestra la correspondencia con el esquema real de Food Store y entrega un PDF dentro del límite de páginas con la tabla de verificación, el contraste de IA y la conclusión dentro del límite de palabras. Las observaciones residuales son decisiones de diseño documentadas, no faltantes de la consigna.

## 7. Correcciones aplicadas en la revisión 2026-11-05

| # | Hallazgo | Corrección |
|---|---|---|
| 1 | Justificación del umbral basada en el promedio | Se justifica por el corte de valor entre $5.300 y $8.400; se aclara que el promedio simple ($7.320) incluye el pedido cancelado y que el de los activos es $9.150 |
| 2 | Falta de trazabilidad de la IA | Se identifica la herramienta (OpenCode / DeepSeek V4.1 Flash), la fecha (2026-11-05) y se agrega `evidencias/ia_consulta.txt` con el prompt y un extracto |
| 3 | Estado de la fuente no reproducible | Se documenta el prerrequisito `schema.sql` → `data.sql` → `objects.sql` → `queries.sql` en README e informe; se regeneraron las evidencias el 2026-11-05 (MongoDB 8.0.23 / PostgreSQL 18.6) |
| 4 | Asimetría semántica en la consulta c) | PostgreSQL usa `dp.producto_id = 7` y ya no filtra `pr.eliminado`; se explica la semántica histórica |
| 5 | Sobreafirmación sobre triggers/ACID | Se reformula: el total se mantiene con triggers sobre `detalle_pedido`; el congelamiento del precio es simétrico y no exclusivo de PostgreSQL |
| 6 | Tipo de IDs | Se aclara que se modelaron como `int` y que correspondería `long` si se superara `2^31-1` |
| 7 | README desactualizado | Se corrige el nombre del enunciado, se agrega `ia_consulta.txt` y la sección de requisitos previos |
| 8 | Presentación genérica en blanco y negro | Se rediseñaron el PDF y el DOCX con bandas de color, encabezados de tabla, bloques de código y pie con numeración; el PDF quedó en 4 páginas |
