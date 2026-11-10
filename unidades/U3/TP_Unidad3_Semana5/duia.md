# DUIA — Declaración de Uso de IA (Unidad 3, Semana 5)

**Equipo:** Escudero / Naranjo

Trabajo: índices, vistas y vista materializada en Food Store.
Herramientas: Kiro (especificar) + OpenCode (generar, modo Build).
Base de pruebas: `copia_trabajo` (200008 pedidos / 400012 detalles), PG 18.
Mediciones del 2026-09-17.

---

## Parte A — Plan de indexado

### A1. Specs de índices (Kiro, modo especificación)
- **Specs:** `ParteA/specs/indice_pedido_fecha_estado.md`, `ParteA/specs/indice_detalle_producto.md`
  (redefinido a producto_id tras hallazgo), `ParteA/specs/indice_pedido_usuario.md`
  (objetivo, consulta, columnas, criterio de aceptación) + spec descartada
  `ParteA/specs/indice_descartado_solo_estado.md`.
- Entregados a OpenCode como contexto, no como "creame un índice".

### A2. Generación de índices (OpenCode, modo Build)
- **Prompt:** "A partir de cada spec y de schema.sql/queries.sql, proponé tipo,
  columnas, orden compuesto y condición parcial, sin modificar tablas".
- **Propuso**: I1 compuesto parcial (fecha, estado), I2 inicial (pedido_id) parcial,
  I3 (usuario_id) parcial + alternativa solo-estado.
- **Corrección propia:** I2 inicial (pedido_id) medido en vivo y DESCARTADO por
  redundante con UNIQUE(pedido_id, producto_id) — el lookup puntual ya usa
  Bitmap sobre el índice implícito (0.401 ms). Redefinido a (producto_id)
  parcial, que elimina el Filter en búsquedas selectivas.
- **Aceptado final** en `ParteA/indices.sql`: I1/I2-redefinido/I3, comentados.
- **Descartado:** índice solo en estado (baja cardinalidad, redundante con I1;
  probado en vivo: el planner lo ignoró y siguió usando I1; DROP INDEX).

### A3. Mediciones (ejecutadas en copia_trabajo)
- **Scripts:** `ParteA/planes/medicion_qA|qB|qC|qD.sql` + `ParteA/planes/medicion_escritura_run.sql`
  (transacción BEGIN … ROLLBACK, stock > 5 para pasar el trigger).
- **Resultados archivados** en `ParteA/planes/q*_antes|despues.txt`: Q-A 42.533 → 4.342 ms
  (~10x, Seq → Bitmap); Q-C 0.227 → 0.224 ms (sin mejora de tiempo, se acepta
  por tamaño: 1824 vs 4400 kB y calce exacto); Q-B agregada 330.904 → 322.528 ms
  y Q-D 179.965 → 173.747 ms, ambas sin cambio de plan (honesto: Seq+Hash gana
  al leer 100%, igual que Semana 3); escritura 28.5 → 22.6/35.6 ms, varianza
  domina, sin degradación sistemática.
- **Verificación:** lectura línea por línea contra schema.sql antes de ejecutar;
  solo copia_trabajo.

---

## Parte B — Vistas

### B1. Specs de vistas (Kiro, modo especificación)
- **Specs:** `ParteB/specs/vista_productos_categoria.md`, `ParteB/specs/vista_pedidos_usuario.md`
  (seguridad: ocultar `contrasena`), `ParteB/specs/vista_detalle_producto.md`
  (columnas exactas, filtro de vigencia, criterio de aceptación por EXCEPT).

### B2. Generación (OpenCode, modo Build)
- **Prompt:** "A partir de cada spec y del esquema, generá CREATE OR REPLACE VIEW
  con esas columnas y filtros, sin tocar tablas".
- **Propuso** las 3 vistas con los JOIN y filtros de vigencia especificados.
- **Decisión propia:** mismos nombres que `objects.sql` (`OR REPLACE`, sin drift)
  para que `ParteB/views.sql` sea standalone tras schema+data y la Semana 5 versione
  la capa de reportes. Nada descartado.

### B3. Verificación (ejecutada en copia_trabajo + base limpia)
- **Script** `ParteB/planes/verificacion_vistas.sql`: doble EXCEPT por vista → 0 filas
  en las 6 direcciones; chequeo `information_schema` confirma que
  `v_pedidos_resumen` no expone `contrasena`; conteos 50009 / 200007 / 400011
  consistentes con 1 fila eliminada por tabla. Salida en `ParteB/planes/equiv_vistas.txt`.
- **Prueba standalone:** `ParteB/views.sql` sobre base nueva (schema+data, sin objects.sql)
  crea las 3 vistas y la equivalencia da 0 en todo (conteos 9/4/8).

---

## Parte C — Vista materializada

### C1. Spec (Kiro, modo especificación)
- **Spec:** `ParteC/specs/vista_materializada_facturacion.md` (reporte elegido por ser el
  más costoso medido: ~330 ms; columnas, GROUP BY, WITH DATA, índice único
  para futuro CONCURRENTLY, criterio < 5 ms).

### C2. Generación (OpenCode, modo Build)
- **Prompt:** "A partir del spec y de la analítica B de queries.sql, generá la
  MV con WITH DATA y su índice único, sin tocar tablas".
- **Propuso** la MV con `date_trunc('month', ...)::date` como clave y el índice
  único (categoria, mes). Aceptado tal cual; nada descartado.
- **Decisión propia:** archivo `ParteC/materializadas.sql` aparte (permitido por la
  consigna) en vez de mezclarlo en `ParteB/views.sql`, para correrlo independiente.

### C3. Medición (ejecutada en copia_trabajo)
- `ParteC/materializadas.sql`: `SELECT 52`. Lectura línea por línea previa; solo crea
  un objeto nuevo, no escribe tablas base.
- Original 330.904 ms → MV 0.081–0.106 ms (~3000x); equivalencia por EXCEPT
  0 filas; `REFRESH ... CONCURRENTLY` verificado en vivo (~371 ms, sin bloqueo
  de lecturas).
