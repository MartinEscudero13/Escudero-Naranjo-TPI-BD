# Declaración de Uso de IA (DUIA) — TP8

**Materia:** Base de Datos II — Tecnicatura Universitaria en Programación  
**Trabajo:** TP N.º 8 — Food Store en la feria  
**Equipo:** Martín Escudero y Lautaro Naranjo  
**Herramientas declaradas:** OpenCode (agentes Plan y Build), Kiro
(spec-driven), SQLite 3.54.1 y PostgreSQL 18.6 como motores de prueba.

## 1. Alcance del uso

La IA se usó como asistente de generación y revisión de SQL, documentación
y planes de prueba. No se usó para tomar decisiones de negocio ni para
inventar resultados: todos los datos son ficticios y todas las salidas se
ejecutaron contra una copia de la base.

## 2. Prompts representativos

Los prompts se escribieron con esquemas y nombres de columnas, sin
contraseñas, mails ni datos personales reales. Ejemplos:

1. “Generá un esquema SQLite 3.37+ con cuatro tablas STRICT para una tablet
   offline: `producto_cache`, `pedido_borrador`, `item_borrador` y
   `cola_sync`. Precio en centavos entero, booleanos 0/1, FK activas,
   CHECK de forma de pago y estados. No incluyas usuarios ni contraseñas.”
2. “Escribí una consulta SQLite que compare las solicitudes PENDIENTES
   contra `snapshot_servidor` y actualice `cola_sync` con RECHAZADO /
   CONFLICTO / SIMULADO_APROBADO. Rojo si el producto no existe, está
   eliminado, no disponible o no alcanza el stock; amarillo si cambió el
   precio; verde si todo coincide. No evalúes las ya resueltas.”
3. “Revisá `schema.sql`, `data.sql`, `objects.sql`, `queries.sql`,
   `transacciones.sql` y `optimizacion_parte2.sql`. Para cada hallazgo
   indicá archivo, problema, decisión (aceptado/corregido/descartado) y
   cómo comprobarlo en la base.”

## 3. Qué se generó, qué se aceptó y qué se descartó

| Salida de IA | Decisión | Verificación |
|---|---|---|
| Esquema SQLite con `STRICT` y `CHECK` | Aceptado con correcciones (precio `INTEGER`, flags `INTEGER`) | `schema_sqlite.sql` + `pruebas_sqlite.sql` |
| Semáforo con `CASE` y `LEFT JOIN` | Aceptado con correcciones (NULL, solo `PENDIENTE`, sin ítems) | C2–C6 en `docs/evidencias/casos_c2_c6.txt` |
| `sp_crear_pedido_v2` con validación de duplicados | Aceptado y probado | Mensaje `El pedido tiene productos duplicados: 1`; conteos `5/9/350` |
| Eliminar todos los índices parciales | **Descartado** | Los parciales de catálogo son útiles; solo el de `usuario.mail` es redundante |
| Simulador completo en Python | **Descartado** | El enunciado permite SQL puro; el semáforo quedó en `semaforo.sql` |
| Reincorporar el índice de Q2 | **Descartado con medición** | 0.323 ms → 0.653 ms, mismo plan (`planes/q2_*.txt`) |
| README con comandos Linux | Aceptado con correcciones | Se agregaron variantes PowerShell y la ruta de `.import` |

## 4. Verificación

Cada script generado se leyó y se ejecutó en una copia de la base:

- SQLite: `schema_sqlite.sql`, `pruebas_sqlite.sql`, `semaforo.sql`.
- PostgreSQL: `v_snapshot_movil.sql`, `verificar_sin_cambios.sql`,
  `sp_crear_pedido_v2.sql`, `ix_usuario_mail_vigente_drop.sql`.
- Casos: C2, C3, C4, C5 y C6 con instantáneas separadas.
- Code review: consultas de conteo, mensajes de error y planes
  `EXPLAIN (ANALYZE, BUFFERS)`.

La evidencia está en `docs/evidencias/` y en `docs/code_review.md`.

## 5. Datos y privacidad

- No se enviaron a la IA contraseñas, mails ni datos personales reales.
- Los datos de la base son ficticios (`Ana Garis`, `juan.perez@mail.com`,
  etc. son parte del seed de la cátedra).
- En la tablet, `usuario` es un alias local (`cliente-1`), no una persona.
- El CSV de la instantánea solo contiene catálogo, precio y stock; no
  contiene usuarios.

## 6. Responsabilidad

El equipo leyó, ejecutó y comprendió cada salida antes de incorporarla.
Lo que no se pudo verificar en este entorno (prueba concurrente de
deadlock con dos sesiones) se declara como no verificado en
`docs/code_review.md`. En la defensa se explicará cada script y cada caso;
lo que no se pueda explicar cuenta como no hecho.
