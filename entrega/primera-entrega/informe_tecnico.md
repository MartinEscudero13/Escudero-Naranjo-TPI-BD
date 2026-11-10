# Informe técnico — Primera entrega parcial TPI «Food Store»

**Equipo:** Martín Escudero y Lautaro Naranjo · **Materia:** Base de Datos II · **Motor:** PostgreSQL 16+
**Alcance:** unidades 1 (integridad, transacciones y concurrencia), 2 (optimización) y 3 (índices, vistas y objetos programables).

Este informe resume lo actuado según los 5 puntos exigidos en las Condiciones de Entrega. El detalle completo está en `foodstore_tpi_documentacion.docx`; las evidencias de ejecución, en los archivos citados en cada sección.

## 1. Qué se implementó en cada unidad

| Unidad | Elementos | Artefacto |
|--------|-----------|-----------|
| U1 — Integridad, transacciones y concurrencia | 5 tablas + 3 ENUM + PK/FK/CHECK/UNIQUE/NOT NULL/DEFAULT; `sp_crear_pedido` con `SELECT ... FOR UPDATE`; escenarios de atomicidad, COMMIT/ROLLBACK, aislamiento y bloqueo de filas | `schema.sql`, `data.sql`, `objects.sql`, `transacciones.sql` |
| U2 — Optimización de consultas | Carga masiva a `copia_trabajo` (50k productos, 20k usuarios, 200k pedidos, 400k detalles); laboratorio Q1/Q2/Q3/QB con planes antes/después; competencia Q5 con 3 estrategias; 2 specs con verificación de equivalencia por doble `EXCEPT` | `carga_masiva.sql`, `optimizacion_parte2.sql`, `q5_competencia.sql`, `parte4_consultas.sql`, `planes/` |
| U3 — Índices, vistas y objetos programables | 6 índices (3 simples + 3 parciales `WHERE eliminado = FALSE`); 4 vistas vigentes; `calcular_total_pedido()`; triggers `trg_subtotal`, `trg_total_ins/upd`, `trg_validar_transicion_estado`, `trg_validar_stock_detalle`; CHECK fecha no futura; borrado lógico transversal | `schema.sql`, `objects.sql`, `queries.sql` (16 HUs + 6 analíticas A–F) |

Cobertura de los 9 objetivos: (1) ER en docx §2 · (2) N:M producto↔pedido resuelta por `detalle_pedido` (docx §3) · (3) 1FN/2FN/3FN + BCNF (docx §3) · (4) DDL `schema.sql` · (5) DML `queries.sql` (JOIN, agregación, subconsultas, GROUP BY/**HAVING** en analítica F, ventana `RANK()`) · (6) vistas/funciones/procedimiento PL/pgSQL · (7) CHECK/UNIQUE/triggers · (8) `transacciones.sql` + §7 del docx · (9) borrado lógico + índices parciales.

## 2. Cómo se probó

- **Orden de ejecución:** `schema.sql → data.sql → objects.sql → queries.sql` (cada uno depende del anterior). `transacciones.sql` no se corre de corrido: secciones 3 y 4 requieren dos sesiones `psql` simultáneas (ver `README.md`).
- **Atomicidad:** conteo de `pedido`/`detalle_pedido` antes y después de dos `CALL sp_crear_pedido` inválidos (producto 999, cantidad 0).
- **COMMIT vs ROLLBACK:** dos secuencias equivalentes sobre `producto.stock`, una confirmada y otra revertida.
- **Aislamiento:** lectura no repetible y lectura fantasma con Sesión A en `READ COMMITTED` vs `SERIALIZABLE` (dos terminales).
- **Bloqueos:** producto 3 con `stock = 1`; Sesión A toma `FOR UPDATE`, Sesión B vende vía `sp_crear_pedido` y queda esperando.
- **Índices:** `EXPLAIN (ANALYZE, BUFFERS, TIMING)` antes/después en `planes/`; equivalencia de specs con doble `EXCEPT` (ambos 0 filas).

## 3. Qué resultados se obtuvieron

- **Atomicidad:** conteos idénticos antes/después (6 pedidos / 11 detalles): nada inválido persistió.
- **COMMIT** confirmó `stock 110 → 160`; **ROLLBACK** descartó `stock = 0` y volvió a 160.
- **Lectura no repetible:** con `READ COMMITTED` la 2ª lectura de A cambió (25→20); con `SERIALIZABLE` se mantuvo estable.
- **Bloqueo:** B quedó esperando hasta el COMMIT de A (varios segundos según la corrida: 27,7 s en la evidencia del docx §7, 5,3 s en la réplica de `capturas/`) y luego falló con `Stock insuficiente (producto 3): hay 0, se piden 1`. El stock nunca quedó negativo: sin `FOR UPDATE` ambas sesiones habrían vendido la última unidad.
- **Lectura fantasma:** el `COUNT` PENDIENTE pasó de 2→3 en `READ COMMITTED`; estable en `SERIALIZABLE`.
- Transcripciones literales en `evidencia_sesiones.md`; explicaciones verificadas en `informe_concurrencia.md`.

## 4. Consultas optimizadas y diferencias antes/después

Mediciones del 2026-09-07 sobre `copia_trabajo` (detalle en `informe_semana3.md` §2 y §5):

| Consulta | Antes | Después | Decisión |
|----------|-------|---------|----------|
| Q1 — productos cat. 2 + precio + orden | 13,221 ms (Bitmap + Filter, 7039 filas removidas) | 11,071 ms (Index Cond de rango, sin Filter) | **Aceptado** (`ix_q1_prod_cat_precio` parcial) |
| Q2 — historial usuario 42 | 0,323 ms | 0,653 ms (mismo plan) | Descartado (ruido, índice redundante) |
| Q3 — top 5 vendidos | 367,893 ms | 296,487 ms (plan idéntico, caché caliente) | Descartado (agregación full-scan: Seq+Hash gana) |
| QB — facturación por mes (bonus) | 620,769 ms | 715,709 ms | Sin mejora (sort externo en disco; no todo se arregla con índices) |
| Q5-E1 — competencia (parcial exacto `disponible AND NOT eliminado`) | 15,272 ms | ~10,2 ms (**1,5x**) | **Ganadora y conservada** |
| Q5-E2 — covering `INCLUDE (nombre, stock)` | — | planner la ignoró | Descartada (índice más grande sin ganancia) |

Estado final en `copia_trabajo`: índices originales + `ix_q1_prod_cat_precio` + E1; el resto eliminado con `DROP INDEX`. Índices parciales: 1568 kB vs 6896 kB de la tabla.

## 5. Herramientas de IA utilizadas

| Herramienta | Finalidad | Aceptado / descartado |
|-------------|-----------|----------------------|
| OpenCode (Plan/Build) | Carga masiva (`carga_masiva.sql`) | Aceptado con 2 correcciones propias (módulo pseudoaleatorio en vez de `ORDER BY random() LIMIT 1`; fix de `cantidad`/`subtotal` con `random()` distintos) |
| OpenCode | Índices Q1/Q2/Q3/Q5/E2 desde el plan real | Aceptados Q1 y E1; Q2/Q3/E2 descartados con evidencia de medición |
| OpenCode | Reglas de negocio (transición de estados, fecha no futura, validación de stock) | Aceptadas tal cual; verificación con UPDATE/INSERT de prueba + ROLLBACK |
| OpenCode | Explicaciones de anomalías (`informe_concurrencia.md`) | Aceptadas; verificadas repitiendo con `SERIALIZABLE` |
| Kiro | Explicación nodo por nodo del plan `q5_E1` (solo texto del plan) | Aceptada como base + 4 correcciones propias (ver `informe_semana3.md` §3 y `respuesta_kiro_parte3.txt`) |

Detalle prompt por prompt en `duia.md`.

## Capturas (verificación visual, carpeta `capturas/`)

1. `capturas/captura1_atomicidad.txt` — conteos 6/11 antes y después de los dos `CALL` inválidos.
2. `capturas/captura2_commit_rollback.txt` — `COMMIT` → stock 160; `ROLLBACK` posterior → 160.
3. `capturas/captura3_planes_Q1_Q5.txt` — Q1 antes (Bitmap + Filter, 13,2 ms) vs después (Index Cond, 11,1 ms); Q5-E1 (~10,2 ms).
4. `capturas/captura4a_sesionB_bloqueada.txt` + `captura4b_sesionA_lock.txt` — B bloqueada (5,3 s en esta réplica) y error `Stock insuficiente (producto 3)`; stock final 0.
5. `capturas/captura5_transicion_estado.txt` — transición PENDIENTE→TERMINADO rechazada por el trigger.
6. `capturas/capturaF_having.txt` — analítica F: 3 categorías con más de un producto vigente.

(Los planes completos están en `planes/`; transcripciones literales en `evidencia_sesiones.md`; detalle en docx §7.)
