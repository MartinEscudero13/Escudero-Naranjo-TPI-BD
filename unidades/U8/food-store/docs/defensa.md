# Ensayo de defensa — 10 minutos

**TP8 · Food Store · Escudero / Naranjo**

## 0:00–1:00 — El problema y la regla de oro

“La tablet vende en una feria sin señal. No puede confirmar ventas ni
decidir precios. Guarda una copia del catálogo, arma borradores y los deja
en una cola. El servidor PostgreSQL es la única fuente de verdad. El móvil
propone, el servidor dispone. `SIMULADO_APROBADO` no es una venta.”

## 1:00–3:00 — El mapa de los tres motores

Mostrar la tabla del informe §3.a:

- **PostgreSQL:** catálogo, usuarios, pedidos, detalles, stock, precio y
  total. Manda sobre todo lo transaccional.
- **MongoDB (U7):** documentos de pedidos con cliente y líneas embebidas.
  Es una copia de lectura para consultas; no manda.
- **SQLite:** catálogo cacheado, borradores y cola. Solo manda sobre el
  `id_local` del borrador y el estado de la cola. Nunca sobre precio,
  stock ni ventas.

## 3:00–5:00 — El semáforo en 30 segundos

Abrir `movil/semaforo.sql` y mostrar las dos vistas:

- `v_evaluacion_item` clasifica cada ítem: inexistente, baja, no
  disponible, stock, precio.
- `v_evaluacion_solicitud` agrega y aplica prioridad rojo > amarillo >
  verde.
- `WHERE estado = 'PENDIENTE'` es la clave de idempotencia.

## 5:00–7:30 — Caso en vivo: C2 (conflicto de precio)

1. Mostrar el borrador de Fugazzeta a 350000.
2. En PostgreSQL: `UPDATE producto SET precio = 3900.00 WHERE id = 2;`
3. Exportar/importar la instantánea.
4. Correr el semáforo: `CONFLICTO`, motivo “precio cambió de 350000 a
   390000”.
5. El cliente acepta: actualizar el ítem a 390000 y crear una solicitud
   nueva con otro UUID.
6. Correr el semáforo: `SIMULADO_APROBADO`.

Cerrar con: “PostgreSQL no cambió: los conteos y el stock son los mismos
antes y después.”

## 7:30–9:00 — Hallazgo de IA

Contar el hallazgo de duplicados:

- La IA detectó que `sp_crear_pedido` no valida productos duplicados.
- El original falla con un error técnico de `UNIQUE`.
- Se corrigió en `sp_crear_pedido_v2.sql`: valida antes de insertar y
  ordena los locks por `producto_id`.
- Se probó: error claro `El pedido tiene productos duplicados: 1` y
  conteos `5 / 9 / 350` antes y después.

Mencionar un descarte: “La IA propuso eliminar todos los índices
parciales; lo descarté porque los de catálogo son útiles. Solo el de
`usuario.mail` era redundante, y lo probé con `EXPLAIN`.”

## 9:00–10:00 — Cierre y preguntas

“La tablet nunca escribe en PostgreSQL. La cola es idempotente por UUID.
El servidor vuelve a validar stock y precio antes de crear el pedido real.
Lo que no se pudo probar en este entorno —el deadlock con dos sesiones— se
declara como no verificado.”

## Preguntas probables

- ¿Por qué centavos? → evitar `REAL` y redondeos.
- ¿Por qué `STRICT`? → SQLite no valida tipos por defecto.
- ¿Qué pasa si se restaura un backup viejo? → las tablets congelan,
  recargan catálogo y reenvían la cola; el servidor reevalúa. Un
  `SIMULADO_APROBADO` no es una venta, así que no hay que “deshacerlo”.
- ¿Dónde va la protección real de idempotencia? → en el servidor, con una
  tabla de `solicitud_uuid` y respuesta guardada.
- ¿Qué se revisa en `CONFLICTO`/`RECHAZADO`? → el encargado de turno al
  cierre; SLA 24 h; métricas semanales.
