## Regla 1 — Transiciones válidas de estado_pedido

- **Herramienta**: OpenCode (modo Plan/Build)
- **Spec/prompt utilizado**: "Necesito un trigger BEFORE UPDATE en la tabla
pedido que impida cambiar la columna estado (tipo estado_pedido) de vuelta a PENDIENTE cuando el valor anterior era CONFIRMADO, TERMINADO o CANCELADO. Si se intenta, debe lanzar una excepción con RAISE EXCEPTION indicando el estado
anterior y el intentado." + la aclaración posterior sobre lista blanca de transiciones válidas.
- **Qué generó**: función `fn_validar_transicion_estado()` + trigger
  `trg_validar_transicion_estado` en objects.sql, con lista blanca de transiciones permitidas
  (PENDIENTE->CONFIRMADO, CONFIRMADO->TERMINADO, PENDIENTE->CANCELADO,
  CONFIRMADO->CANCELADO) y TERMINADO/CANCELADO como estados finales.
- **Qué se aceptó**: el código tal cual lo generó OpenCode, sin cambios manuales.
- **Qué se modificó o descartó**: nada.
- **Verificación realizada**: 4 UPDATE de prueba contra copia_trabajo
  dentro de transacciones separadas — 1 válido (PENDIENTE->CONFIRMADO,
  OK) y 3 inválidos (CONFIRMADO->PENDIENTE, TERMINADO->CONFIRMADO,
  CANCELADO->TERMINADO), los 3 bloqueados con el mensaje esperado.
  Todas las transacciones cerradas con ROLLBACK (solo prueba).

  ## Regla 2 — pedido.fecha no posterior a created_at

- **Herramienta**: OpenCode (modo Plan/Build)
- **Spec/prompt utilizado**: "Necesito una restricción de integridad en
  la tabla pedido que impida que la columna fecha sea posterior a la
  columna created_at. Si es posible como CHECK constraint declarativo,
  preferí esa opción antes que un trigger."
- **Qué generó**: bloque `DO $$ ... END $$` idempotente (con
  `IF NOT EXISTS` sobre pg_constraint) que agrega
  `ALTER TABLE pedido ADD CONSTRAINT chk_pedido_fecha_no_futura
  CHECK (fecha <= created_at::date)` en objects.sql.
- **Qué se aceptó**: el código tal cual, sin cambios manuales (Opción A:
  ALTER TABLE en objects.sql, en vez de modificar schema.sql).
- **Qué se modificó o descartó**: se descartó la Opción B (agregar
  directo en schema.sql), porque hubiera requerido resetear la base.
- **Verificación realizada**: contra copia_trabajo, dentro de
  transacciones separadas — INSERT con fecha 2026-12-31 y created_at
  2026-01-01 (inválido, bloqueado por el CHECK con el mensaje esperado)
  e INSERT con fecha = CURRENT_DATE y created_at por defecto (válido,
  INSERT 0 1). Ambas transacciones cerradas con ROLLBACK.

  ## Regla 3 — Validación de stock en detalle_pedido

- **Herramienta**: OpenCode (modo Plan/Build)
- **Spec/prompt utilizado**: "Necesito un trigger BEFORE INSERT en la
  tabla detalle_pedido que impida insertar una fila cuya columna
  cantidad sea mayor al stock disponible del producto correspondiente..."
  + ajustes acordados: revalidar también en UPDATE OF cantidad, mantener
  filtro eliminado = FALSE, y usar SELECT ... FOR UPDATE sobre producto
  para evitar condiciones de carrera entre inserts concurrentes.
- **Qué generó**: función `fn_validar_stock_detalle()` + trigger
  `trg_validar_stock_detalle` (BEFORE INSERT OR UPDATE OF cantidad ON
  detalle_pedido) en objects.sql, con bloqueo `FOR UPDATE` sobre la fila
  de producto, consistente con el patrón ya usado en sp_crear_pedido.
- **Qué se aceptó**: el código tal cual, sin cambios manuales.
- **Qué se modificó o descartó**: nada; se discutieron y aceptaron las
  3 sugerencias de OpenCode antes de generar el código final.
- **Verificación realizada**: contra copia_trabajo, en transacciones
  separadas — INSERT con producto sin stock/no disponible (Humita,
  bloqueado con "Producto 6 no disponible"), UPDATE de cantidad por
  encima del stock (Napolitana, bloqueado con "Stock insuficiente:
  hay 10, se piden 15"), e INSERT válido dentro del stock disponible
  (Muzzarella, INSERT 0 1). Todas cerradas con ROLLBACK.

  
## Parte 2 — Anomalías de concurrencia

- **Herramienta**: OpenCode (modo Plan/Build), consultado directamente
  sobre cada escenario ya reproducido con dos sesiones psql.
- **Qué se le pidió**: explicación de por qué ocurre cada anomalía
  (lectura no repetible, espera por bloqueo, lectura fantasma) y qué
  nivel de aislamiento o mecanismo la evita.
- **Qué generó**: las explicaciones que constan en informe_concurrencia.md,
  columna "Explicación de la IA" de cada escenario.
- **Qué se aceptó**: las 3 explicaciones, sin modificaciones.
- **Verificación realizada**: cada explicación se verificó repitiendo el
  experimento con el nivel de aislamiento propuesto (SERIALIZABLE en los
  3 casos) contra copia_trabajo, confirmando el cambio de comportamiento
  esperado.

## Parte 3 — Lectura crítica

- **Herramienta**: OpenCode (modo Plan/Build).
- **Qué se le pidió**: identificar qué haría realmente cada uno de los
  dos scripts del enunciado y proponer la corrección.
- **Qué generó**: el análisis y las versiones corregidas que constan en
  ejercicio_lectura_critica.md.
- **Qué se aceptó**: el análisis tal cual, sin cambios.
- **Verificación realizada**: lectura manual del razonamiento (comportamiento
  de NOT IN con NULL en Postgres, y falta de WHERE en un UPDATE) contra
  el comportamiento documentado de PostgreSQL.

## Semana 3 — Optimización asistida por IA

- **Herramienta**: OpenCode (modo Plan/Build).
- **Parte 1 (carga masiva)**: spec "generate_series 50k productos / 20k
  usuarios / 200k pedidos + detalles, respetar CHECK/UNIQUE/FK/fecha no
  futura, sin PL/pgSQL, solo copia_trabajo".
  Qué generó: primer borrador de `carga_masiva.sql`.
  Qué se aceptó con modificaciones propias: (1) se reemplazó
  `ORDER BY random() LIMIT 1` por fila (costo O(200k·N), inviable) por
  numeración única + módulo pseudoaleatorio; (2) se corrigió bug donde
  `cantidad` y `subtotal` usaban `random()` distintos (inconsistencia
  cantidad*precio). Deshabilitación de triggers USER solo en carga +
  recálculo de total + `ANALYZE` se mantuvo.
  Verificación: lectura línea por línea contra `schema.sql` (CHECKs,
  UNIQUE mail, FKs, `chk_pedido_fecha_no_futura`) + guarda
  `current_database() <> 'copia_trabajo'` → EXCEPTION. **Ejecutado
  2026-09-07 contra `copia_trabajo`** (password del equipo, respaldo
  `respaldo.sql`): `INSERT 0 50000/20000/200000/400000`,
  conteos 50010/20005/200008/400012, 0 totales en cero, 0 mails dup,
  0 huérfanos, `ANALYZE` final.

- **Herramienta**: OpenCode (modo Plan/Build).
- **Partes 2 y 5 (índices Q1/Q2/Q3/Q5)**: spec "a partir del plan real y
  el esquema, proponer índices justificando qué nodo atacan".
  Qué generó: líneas base `optimizacion_parte2.sql` y
  `q5_competencia.sql` (compuesto parcial `(categoria_id, precio DESC)`
  `WHERE disponible AND NOT eliminado`, variante covering con
  `INCLUDE`, parcial en `pedido(usuario_id)`, índice en
  `detalle_pedido(producto_id)`).
  Qué se aceptó / descartó: E1 aceptada (elimina el `Filter` llevando el
  rango al `Index Cond`; el `Sort` persiste y se explica en el informe).
  Covering E2 probada y descartada (el planner la ignoró); índice solo en
  `precio` descartado (no filtra categoría ni evita Sort). Q3 medido:
  el índice no cambió el plan porque la agregación lee el 100% y el
  `Seq+Hash` sigue ganando (descartado con `DROP`).
  Verificación: **`EXPLAIN (ANALYZE, BUFFERS)` antes/después medidos
  2026-09-07 en `planes/`** — Q1 13.221→11.071 (aceptado), Q2/Q3 sin
  mejora (descartados con `DROP`), Q5 15.272→~10.2 con E1 (ganadora),
  E2/covering ignoradas por el planner (descartadas). Criterio: ganó el
  tiempo real, no el `cost`.

- **Herramienta**: OpenCode (modo Plan/Build).
- **Parte 5 (consulta cátedra)**: se detectó que la consulta literal no
  corre (`producto.activo` no existe en `schema.sql`; solo
  `disponible` + `eliminado`). Mapeo adoptado:
  `activo=TRUE ≡ disponible=TRUE AND eliminado=FALSE`, documentado en
  `q5_competencia.sql` e `informe_semana3.md` §5.

- **Herramienta**: OpenCode (modo Plan/Build).
- **Parte 4 (specs)**: specs precisas en `parte4_consultas.sql`
  (tablas, filtro borrado lógico, columnas, orden, corte) + versión IA
  y versión propia alternativa por spec, con doble `EXCEPT` ejecutado
  en base: spec 1 (4 y 4 filas, 0/0) y spec 2 (91204 y 91204 filas, 0/0).

- **Herramienta**: Kiro (IDE, modo Ask).
- **Parte 3 (lectura crítica)**: spec "explicá nodo por nodo el plan
  EXPLAIN ANALYZE, solo con el texto del plan, sin otro contexto".
  Prompt exacto archivado en `prompt_kiro_parte3.txt` (plan de
  `q5_E1.txt` pegado al final), corrido a mano en el IDE porque
  `kiro chat` no corre en sesión no interactiva. Respuesta guardada en
  `respuesta_kiro_parte3.txt`.
- **Qué se aceptó**: la explicación como base del contraste (orden de
  ejecución, `width=0`→TIDs, buffers acumulativos 865=862+3, quicksort
  en memoria sin spill).
- **Qué se corrigió**: 4 hallazgos en `informe_semana3.md` §3 — `read`
  no es necesariamente disco físico; el `Recheck` es obligatorio aun
  con páginas exact (0 lossy); el Planning de 4,2 ms no se explica por
  1 página de catálogo; y el "índice con precio DESC" propuesto para un
  futuro `LIMIT` ya existe (E1), solo faltaría el `LIMIT`.
- **Verificación realizada**: contraste frase por frase contra
  `planes/q5_E1.txt` (cost/actual/rows/buffers línea por línea).