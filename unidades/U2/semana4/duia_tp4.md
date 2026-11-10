## TP Semana 4 — DUIA (Declaración de Uso de IA)

## Parte 1 — Índices QB/QC

- **Herramienta**: asistente IA de esta sesión de trabajo (esta conversación,
  en el rol de OpenCode, la IA de la cátedra, usada como motor primario del TP).
- **Spec/prompt utilizado**: planes reales QB (`q4_b_antes.txt`, 3× Hash Join +
  Seq Scan + Sort en disco) y QC (`q4_c_antes.txt`, Hash Join + Seq Scan +
  HashAggregate con spill), con la directiva "proponé índices/reescrituras
  justificando por nodo de join concreto, no generalidades".
- **Qué generó**: 3 parciales `WHERE eliminado = FALSE`:
  `ix_q4_detalle_pedido_vig (pedido_id)`, `ix_q4_detalle_prod_vig (producto_id)`,
  `ix_q4_pedido_usuario_vig (usuario_id)`.
- **Qué se aceptó / descartó**: los 3 medidos y **descartados con DROP INDEX**:
  planes idénticos (`cost` iguales), QB 353.702→291.584 solo caché
  (hit 1762→7374), QC 183.549→174.672 ruido. En agregaciones totales
  `Seq + Hash` sigue ganando (igual que Semana 3 Q2/Q3/QB).
- **Verificación realizada**: `EXPLAIN (ANALYZE, BUFFERS, TIMING)` antes/después
  en `unidades/U2/semana4/planes/` — QB `q4_b_antes|despues.txt`, QC `q4_c_antes|despues.txt`.

## Parte 2 — Lectura crítica

- **Herramienta**: asistente IA de esta sesión, aplicando la directiva literal
  de cátedra como si fuera un chat en modo Ask (solo el texto del plan QB,
  sin esquema, consultas ni índices; no se abrió un chat Ask separado).
- **Qué se le pidió**: directiva literal de cátedra (solo el texto del plan QB,
  sin esquema ni consultas). Prompt archivado en `unidades/U2/semana4/prompt_tp4_parte2.txt`.
- **Qué generó**: explicación nodo por nodo en `unidades/U2/semana4/respuesta_ia_parte2.txt`
  (joins con detalle como externa / hashes como internas, cost vs Execution
  Time, Sort en disco como cuello, pronóstico de que un índice no evitaría
  el Seq Scan).
- **Qué se aceptó**: la explicación como base del contraste.
- **Qué se corrigió**: nada — contraste 3/3 correctas en `informe_semana4.docx`
  §2 (no inventa Nested Loop inexistente; no confunde cost con actual time).
- **Verificación realizada**: contraste frase por frase contra
  `unidades/U2/semana4/planes/q4_b_antes.txt` (Hash Cond, actual time, rows, buffers).

## Parte 3 — Specs y equivalencia

- **Herramienta**: asistente IA de esta sesión (en el rol de OpenCode).
- **Specs redactadas** (fijan tablas, `eliminado=FALSE` en cada tabla, columnas,
  partición/orden y desempate, sin `SELECT *`): (a) ranking con `RANK()`
  (solo usuarios con ≥1 pedido vigente, desempate `id ASC`); (b) productos con
  `precio > AVG` de su `categoria_id` (orden `precio DESC, id ASC`).
  Correcciones propias a la guía descartada: `mail` (no `email`), `usuario_id`
  (no `id_usuario`), `producto.precio` (no "precio_unitario"), sin `JOIN`
  fantasma a detalle en el ranking.
- **Qué generó**: A1 (JOIN+GROUP BY+ventana) y A2 (CTE+ventana); B1
  (subconsulta correlacionada) y B2 (CTE+JOIN). Scripts en
  `unidades/U2/semana4/parte3_consultas.sql`, verificación doble `EXCEPT` en
  `unidades/U2/semana4/parte3_verificacion.sql`.
- **Verificación realizada**: equivalencia por construcción + `EXCEPT` en base
  ejecutado (`unidades/U2/semana4/parte3_verificacion.sql`): **0 filas en los 4 sentidos**.

## Parte 4 — Competencia

- **Herramienta**: asistente IA de esta sesión (en el rol de OpenCode).
- **Consulta común**: QB (facturación por categoría y mes).
- **Estrategias**: las 3 de Parte 1 (medidas y descartadas); E0 testigo gana.
- **Verificación realizada**: `unidades/U2/semana4/parte4_competencia.sql` +
  `unidades/U2/semana4/planes/q4_comp_antes.txt` + tabla §4 del informe.
