# Informe de mediciones — Unidad 3, Semana 5

**Equipo:** Escudero / Naranjo

Base: `copia_trabajo`, PostgreSQL 18.6, mediciones del 2026-09-17.
Volumen: producto 50010 / pedido 200008 / detalle_pedido 400012.
Índices previos de Semana 3 presentes (`ix_q1_prod_cat_precio`, `ix_prod_cat_precio_vig`).
Protocolo: respaldo previo, `ANALYZE`, `EXPLAIN (ANALYZE, BUFFERS)` antes →
crear objeto → medir después. Planes en `ParteA/planes/`, `ParteB/planes/` y `ParteC/planes/`.
Los tiempos citados son los de los archivos `ParteA/planes/q*_antes|despues.txt`.

---

## Parte A — Plan de indexado (`ParteA/indices.sql`, specs en `ParteA/specs/indice_*.md`)

| Consulta | Antes | Después | Decisión |
|---|---|---|---|
| Q-A · confirmados del mes | 42.533 ms | 4.342 ms (~10x) | ACEPTADO |
| Q-B · facturación (agregada) | 330.904 ms | 322.528 ms (ruido) | ACEPTADO por mejora selectiva |
| Q-C · historial usuario 42 | 0.227 ms | 0.224 ms | ACEPTADO por tamaño y calce |
| Q-D · ranking gasto (testigo) | 179.965 ms | 173.747 ms (ruido) | Sin índice nuevo |
| Escritura · 500 INSERT | 28.536 ms | 22.578 / 35.599 ms | Sin degradación medible |
| Descarte · solo estado | — | Planner lo ignoró | DROP INDEX |

### 1. Q-A — Pedidos confirmados del mes (`ix_pedido_fecha_estado_vig`, 1368 kB)
- Antes (`qA_antes.txt`): Parallel Seq Scan sobre pedido, Filter con 65692 filas
  removidas por worker, Buffers read 3932. Execution Time: **42.533 ms**.
- Después (`qA_despues.txt`): Bitmap Heap Scan, Recheck Cond con vigencia,
  Bitmap Index Scan sobre `ix_pedido_fecha_estado_vig`, Heap Blocks exact=1561,
  Buffers hit 1582. Execution Time: **4.342 ms (~10x)**.
> Decisión: **ACEPTADO**.

### 2. Q-B — Facturación por categoría y mes (`ix_detalle_producto_vig`, 3744 kB)
- Agregación total, antes (`qB_antes.txt`): Parallel Seq Scan sobre detalle
  (400k) + Hash Joins + Sort external merge en disco. Execution Time: **330.904 ms**.
- Agregación total, después (`qB_despues.txt`): plan idéntico. Execution Time:
  **322.528 ms (ruido, sin mejora)**. La agregación lee el 100% y el Seq+Hash sigue
  ganando, igual que Q3/QB de Semana 3. Se documenta de todos modos.
- Búsqueda selectiva por producto, antes: Index Scan con `ix_detalle_producto_id`
  + Filter (NOT eliminado), 0.209 ms. Después (`qB2_selectivo_despues.txt`):
  Index Scan con `ix_detalle_producto_vig`, sin Filter, 0.126 ms.
> Decisión: **ACEPTADO por la mejora selectiva** (plan más limpio, vigencia en el
> índice), no por la agregación total.

### 3. Q-C — Historial por usuario (`ix_pedido_usuario_vig`, 1824 kB vs 4400 kB del completo)
- Antes (`qC_antes.txt`): Nested Loop + Bitmap Heap Scan con
  `ix_pedido_usuario_id` + Filter (NOT eliminado). Execution Time: **0.227 ms**.
- Después (`qC_despues.txt`): el mismo acceso (Nested Loop + Bitmap Heap Scan) pero con `ix_pedido_usuario_vig`,
  vigencia en el Recheck Cond, el planner prefiere el parcial.
  Execution Time: **0.224 ms (sin mejora de tiempo)**.
> Decisión: **ACEPTADO por tamaño y calce exacto** (58% más chico, predicado
> de vigencia absorbido; a futuro podría reemplazar al completo).

### 4. Q-D — Ranking de usuarios por gasto, testigo sin mejora (analítica C)
- Antes (`qD_antes.txt`, con I3 quitado a propósito): Seq Scan sobre los 200008
  pedidos + GroupAggregate + WindowAgg. Execution Time: **179.965 ms**.
- Después (`qD_despues.txt`, con I3 recreado): plan idéntico, Seq Scan.
  Execution Time: **173.747 ms (ruido)**.
> Decisión: **sin índice nuevo**; confirma el límite ya visto en Semana 3
> (ningún índice evita leer el 100% en una agregación total) y completa las
> 3 consultas con Seq Scan exigidas (Q-A, Q-B, Q-D).

### Escritura — 500 INSERT en detalle_pedido (`ParteA/planes/medicion_escritura_run.sql`)
Transacción reversible (BEGIN … ROLLBACK): alta de 1 pedido + 500 detalles
con stock válido (triggers de validación, subtotal y total activos).
- Antes (pre-índices): **28.536 ms**. Después: **22.578 ms** y **35.599 ms**
  en repetición (`ParteA/planes/escritura_despues.txt`).
> Conclusión: **sin degradación sistemática medible** (la varianza entre
> corridas domina). El costo real de los 3 índices es espacio (~7 MB en total)
> + mantenimiento por fila escrita, no tiempo observable en 500 filas.

### 5. Índice descartado por sobreindexación
`ix_pedido_solo_estado ON pedido (estado)`: solo 4 valores (baja cardinalidad),
no resuelve rango de fecha ni JOIN, redundante con I1.
Prueba en vivo: creado como `ix_pedido_solo_estado_test`, el `EXPLAIN` de Q-A
siguió eligiendo `ix_pedido_fecha_estado_vig`; se eliminó con `DROP INDEX`.
DESCARTADO, no entra en `ParteA/indices.sql`.
Descarte adicional durante el diseño: `detalle_pedido(pedido_id)` parcial,
redundante con `UNIQUE(pedido_id, producto_id)` (medido: el lookup puntual por
pedido ya usa Bitmap sobre el índice implícito de la restricción, 0.401 ms).

---

## Parte B — Vistas (`ParteB/views.sql`, specs en `ParteB/specs/vista_*.md`)

| Vista | Verificación | Resultado |
|---|---|---|
| V1 `v_productos_vigentes` | Doble EXCEPT | 0 / 0 · 50009 filas |
| V2 `v_pedidos_resumen` | Doble EXCEPT + sin `contrasena` | 0 / 0 · 200007 filas |
| V3 `v_pedido_detalle` | Doble EXCEPT | 0 / 0 · 400011 filas |

Verificación: `ParteB/planes/verificacion_vistas.sql`, ejecutado en `copia_trabajo`,
salida en `ParteB/planes/equiv_vistas.txt`.

### Equivalencia (doble EXCEPT, 0 filas en las 6 direcciones)
- V1 (`v_productos_vigentes`) vista↔manual: 0 / 0. Conteos: 50009 vigentes.
- V2 (`v_pedidos_resumen`) vista↔manual: 0 / 0. Conteos: 200007 vigentes.
- V3 (`v_pedido_detalle`) vista↔manual: 0 / 0. Conteos: 400011 vigentes.
> Las 3 vistas se dan por válidas.

### Standalone en base limpia
`ParteB/views.sql` probado además sobre base nueva (`schema.sql` + `data.sql`, sin
`objects.sql`): crea las 3 vistas sin errores y la verificación da 0 filas en
las 6 direcciones, con conteos 9 / 4 / 8 (consistentes con `data.sql` menos 1
fila eliminada por tabla). Base de prueba eliminada después.

### Seguridad (V2)
`SELECT column_name FROM information_schema.columns WHERE table_name =
'v_pedidos_resumen' AND column_name = 'contrasena'` → 0 filas: la vista expone
solo `nombre || apellido`, nunca `contrasena` (tampoco mail/celular). Se puede
otorgar `GRANT SELECT ON v_pedidos_resumen` sin acceso a la tabla `usuario`.

---

## Parte C — Vista materializada (`ParteC/materializadas.sql`, spec en `ParteC/specs/`)

| Medición | Original | MV | Decisión |
|---|---|---|---|
| Consulta del reporte | 330.904 ms | 0.081–0.106 ms (~3000x) | Materializar |
| Equivalencia | — | 0 filas EXCEPT | Válida |
| Refresco | Bloquea lecturas | CONCURRENTLY ~371 ms | Cron 03:00 diario |

MV `mv_facturacion_categoria_mes` + índice único `ux_mv_facturacion_cat_mes
(categoria, mes)`. Creada con `SELECT 52` (52 grupos categoría×mes).

### Medición: consulta original vs MV (`ParteA/planes/qB_antes.txt`, `ParteC/planes/qMV_despues.txt`)
- Original (analítica B, 4 JOIN + GroupAggregate sobre 400k detalles): **330.904 ms**.
- `SELECT * FROM mv_facturacion_categoria_mes ORDER BY mes, facturado DESC`:
  Seq Scan sobre 52 filas + quicksort en memoria, Buffers hit=7.
  Execution Time: **0.081–0.106 ms (~3000x)**.
- Equivalencia: consulta original `EXCEPT` contenido de la MV → **0 filas**.

### Refresco
- `REFRESH MATERIALIZED VIEW CONCURRENTLY` probado en vivo: funciona
  (el índice único lo habilita) y tarda **~371 ms** (re-ejecuta la consulta
  base) **sin bloquear lecturas** concurrentes; el `REFRESH` simple sí tomaría
  `ACCESS EXCLUSIVE` y bloquearía el tablero.
- Frecuencia propuesta: **1 vez por día, de noche** (cron 03:00). El reporte es
  mensual por mes cerrado: durante el día los meses pasados no cambian y solo
  el mes en curso queda desactualizado como máximo 24 h. Si el negocio exige
  ver la venta del día, alternativa cada hora en horario comercial (costo:
  ~0.4 s de cómputo por refresh, lecturas nunca bloqueadas).
- Implicancia para usuarios: dato **eventualmente consistente** — las ventas
  posteriores al último refresh no aparecen hasta el siguiente; debe indicarse
  en el reporte ("datos al <fecha-hora del refresh>") para no tomar decisiones
  con foto vieja.

---

