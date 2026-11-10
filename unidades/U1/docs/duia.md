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