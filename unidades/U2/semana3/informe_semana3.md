# TP Semana 3 — Optimización asistida por IA sobre Food Store

Base de Datos II · Unidad 2 · Food Store en `copia_trabajo` (PostgreSQL 18.6).
Equipo: Escudero / Naranjo. Mediciones del 2026-09-07.

## Parte 1 — Carga masiva

Script: `carga_masiva.sql`, ejecutado solo contra `copia_trabajo` (el script
aborta con `RAISE EXCEPTION` en cualquier otra base), dentro de una
transacción, con respaldo previo (`respaldo_20260907_0940.sql`, vía `pg_dump`)
y `ANALYZE` al final.

| Tabla | Antes | Después |
|---|---|---|
| producto | 10 | 50.010 |
| usuario | 5 | 20.005 |
| pedido | 8 | 200.008 |
| detalle_pedido | 12 | 400.012 |

Salida de la corrida: `INSERT 0 50000 / 20000 / 200000 / 400000` más
`UPDATE 200000` (recalculo de totales). Verificación posterior: 0 pedidos con
total en cero, 0 mails duplicados, 0 detalles sin pedido.

Dos correcciones propias al borrador de la IA antes de ejecutar: se reemplazó
el `ORDER BY random() LIMIT 1` por fila (costo inviable) por numeración única
con módulo pseudoaleatorio, y se corrigió un bug donde `cantidad` y `subtotal`
usaban llamadas distintas a `random()`. Los triggers de carga se apagaron solo
durante el bulk y se reencendieron después.

## Parte 2 — Laboratorio (planes en `planes/`)

Resumen:

| Consulta | Antes (ms) | Después (ms) | Mejora | Decisión |
|---|---|---|---|---|
| Q1 — Productos cat. 2 + precio + orden | 13.221 | 11.071 | 1.2x | Aceptado |
| Q2 — Historial usuario 42 | 0.323 | 0.653 | — | Descartado |
| Q3 — Top 5 vendidos | 367.893 | 296.487 | — | Descartado |
| QB — Facturación por mes (bonus) | 620.769 | 715.709 | — | Sin mejora |

Detalle por consulta:

**Q1 — Productos categoría 2, precio 1000–3000, ordenados (HU-PROD-01).**
Plan antes (`q1_antes.txt`): Bitmap Heap Scan con `ix_producto_categoria_id` +
Filter (7039 filas removidas) + Sort quicksort.
Cambio: `ix_q1_prod_cat_precio (categoria_id, precio DESC)` parcial vigente.
El rango de precio pasa al Index Cond y el Filter desaparece.
Plan después (`q1_final.txt`): Bitmap Index Scan con Index Cond de rango, sin
Filter. El Sort persiste (5464 filas, 11%: el planner prefiere bitmap+sort).

**Q2 — Historial del usuario 42 (HU-PED-01).**
Plan antes (`q2_antes.txt`): Index Scan con `ix_pedido_usuario_id`, 12 filas.
Cambio: parcial `ix_q2_pedido_usuario_vig (usuario_id)`.
Plan después (`q2_despues.txt`): mismo plan, sin mejora (ruido de medición).
Descartado con DROP INDEX por redundante; queda como caso testigo.

**Q3 — Top 5 más vendidos (analítica A).**
Plan antes (`q3_antes.txt`): Seq Scan sobre 400k detalles + Hash Join +
HashAggregate. Cambio: `ix_q3_detalle_prod_vig (producto_id)`.
Plan después (`q3_despues.txt`): idéntico, índice ignorado (la diferencia es
caché caliente). Descartado: la agregación lee toda la tabla y el Seq+Hash
sigue ganando.

**QB — Facturación por categoría y mes (analítica B, bonus).**
Plan antes (`qb_antes.txt`): joins paralelos + Sort con external merge en
disco (4.4 MB). Sin índice viable (se probó el de Q3).
Plan después (`qb_despues.txt`): mismo plan. Sin mejora: no todo se arregla
con índices.

También se probó un covering `ix_q1_cov ... INCLUDE (nombre, stock)`: el
planner nunca lo usó y se eliminó (índice más grande sin cambio de plan no
se justifica).

## Parte 3 — Lectura crítica (con Kiro)

Se tomó `planes/q5_E1.txt` y se pidió a Kiro que lo explique nodo por nodo sin
más contexto que el texto del plan (prompt en `prompt_kiro_parte3.txt`,
respuesta en `respuesta_kiro_parte3.txt`). Contraste frase por frase:

1. "Ejecución de adentro hacia afuera; `width=0` por TIDs; 5467 vs 5572 (~2%)"
   → **Sí.** Hijos primero; 105/5467 ≈ 1.9% de subestimación.
2. "Leyó 24 páginas de disco" (hit=3, read=24) → **No (menor).**
   `read` son bloques pedidos al SO, no necesariamente disco físico.
3. "862 del heap + 3 del índice en hit" → **Sí.** Buffers acumulativos:
   865 − 3 = 862 páginas del heap en hit.
4. El Recheck existe por "baja resolución del bitmap" → **Parcial.**
   El Recheck es obligatorio siempre; hubo 0 páginas lossy (`exact=862`).
   Sí es correcto que descartó cero filas (entran y salen 5572).
5. "Planning de 4.213 ms por catálogo frío (read=1)" → **No verificable.**
   Una página no explica 4.2 ms; más probable ruido de primera ejecución.
6. "Con LIMIT, un índice con precio DESC permitiría un Index Scan" → **No.**
   E1 ya es `(categoria_id, precio DESC)`; con LIMIT se reusaría ese índice.
7. Distingue `cost` / `actual time` / `Execution Time` (Sort 0.294 ms de salida)
   → **Sí.** Aritmética correcta; no confunde costo con ms.

Balance: 4 correctas, 1 parcial, 2 incorrectas menores y 1 especulación.

## Parte 4 — Specs y equivalencia (verificadas en base)

Script: `parte4_consultas.sql`.

Spec 1 (resumen): para cada categoría vigente, nombre y cantidad de productos
vigentes (incluye 0). Columnas `categoria, cantidad`. Orden `cantidad DESC`.
Sin `LIMIT`. Sin `SELECT *`.
A1 (LEFT JOIN + GROUP BY) y B1 (subconsulta escalar): 4 y 4 filas (Pizzas
12503, Empanadas 12503, Bebidas 12502, Postres 12501). `A1 EXCEPT B1` y
`B1 EXCEPT A1` devuelven 0 filas: equivalentes.

Spec 2 (subconsulta): pedidos vigentes con total mayor al promedio vigente.
Solo tabla `pedido`. Columnas `id, total`. Orden `total DESC`. Sin `LIMIT` ni
`HAVING`.
A2 (subconsulta) y B2 (CTE + CROSS JOIN): 91204 y 91204 filas (tope: id 18299,
total 49915.00). Doble `EXCEPT` con 0 filas: equivalentes.

## Parte 5 — Competencia

La consulta literal de la cátedra no corre: `producto` no tiene columna
`activo` (solo `disponible` + `eliminado`). Mapeo adoptado:
`activo = TRUE` equivale a `disponible = TRUE AND eliminado = FALSE`.

| Estrategia | Antes (ms) | Después (ms) | Mejora |
|---|---|---|---|
| E0 testigo (solo ANALYZE) | 15.272 | — | 1.0x |
| E1 ganadora (parcial exacto) | 15.272 | ~10.2 | 1.5x |
| Variante con índice Q1 | 15.272 | 12.117 | 1.3x |
| E2 covering | — | 7.498, sin ganancia | Descartada |

Detalle:

**E0 testigo.** Solo `ANALYZE`, con el índice original: Bitmap + Filter (6932
filas removidas) + Sort.
**E1 ganadora.** `ix_prod_cat_precio_vig (categoria_id, precio DESC)` parcial
`disponible AND NOT eliminado`: Bitmap con Recheck completo, sin Filter.
Corridas: 7.5 / 11.0 / 10.1 / 10.3.
**Variante Q1.** Q5 usando `ix_q1_prod_cat_precio`: Bitmap + Filter residual
(`disponible`). Peor que E1 porque el predicado parcial no calza exacto.
**E2 descartada.** Covering `INCLUDE (nombre, stock)`: el planner la ignoró y
usó el índice de Q1. Índice más grande sin ganancia: DROP INDEX.

Gana E1 por tiempo real, no por costo. Cada índice parcial ocupa 1568 kB
frente a 6896 kB de la tabla. Estado final en `copia_trabajo`: índices
originales más `ix_q1_prod_cat_precio` y E1; el resto se eliminó con evidencia.

## DUIA (detalle en `duia.md`, sección Semana 3)

| Herramienta | Para qué | Prompt / spec (resumen) | Resultado |
|---|---|---|---|
| OpenCode | Carga masiva | generate_series 50k/20k/200k, respetar restricciones, sin PL/pgSQL, solo copia_trabajo | Aceptado con 2 correcciones propias |
| OpenCode | Índices Q1/Q2/Q3/Q5/E2 | Proponer desde el plan real, justificando por nodo | Aceptados Q1 y E1; resto descartados con evidencia |
| OpenCode | Revisión de `activo` y specs P4 | Comparar contra el esquema; specs precisas | Mapeo adoptado; equivalencia verificada |
| Kiro | Explicación del plan q5_E1 (Parte 3) | Solo el texto del plan, sin contexto | Aceptada como base + 4 correcciones propias |
