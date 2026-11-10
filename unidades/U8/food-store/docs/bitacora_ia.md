# Bitácora de uso de IA — TP8

**Herramientas:** OpenCode (agentes Plan y Build), Kiro (spec-driven).  
**Datos enviados:** solo esquemas, nombres de columnas y datos ficticios de
laboratorio. No se enviaron contraseñas, mails ni datos personales reales.

---

## Entrada 1 — Esquema SQLite

**Qué le pedí:** “Generá un esquema SQLite 3.37+ con cuatro tablas STRICT
para una tablet offline: `producto_cache`, `pedido_borrador`,
`item_borrador` y `cola_sync`. Precio en centavos entero, booleanos 0/1,
FK activas, CHECK de forma de pago y estados. No incluyas usuarios ni
contraseñas.”

**Qué acepté:** la estructura de las cuatro tablas, las PK/FK, los `CHECK`
de `cantidad > 0`, `precio_centavos >= 0`, `disponible/eliminado IN (0,1)`
y los estados de `cola_sync`. También acepté el uso de `STRICT`.

**Qué corregí:** la IA propuso `NUMERIC` para el precio y `BOOLEAN` para
los flags. SQLite `STRICT` no tiene `NUMERIC`/`BOOLEAN`; se cambió a
`INTEGER` con `CHECK`. Para la tabla de staging `snapshot_servidor` la IA
proponía convertir los booleanos a `INTEGER` al importar; como psql exporta
`t/f`, se guardaron como `TEXT` y la conversión se hace en
`recargar_catalogo.sql`. Así el CSV entra directo.

**Verificación:** `sqlite3 foodstore_movil.db < schema_sqlite.sql` crea la
base desde cero; `pruebas_sqlite.sql` inserta un borrador completo y C7
falla como se espera.

---

## Entrada 2 — Semáforo

**Qué le pedí:** “Escribí una consulta SQLite que compare las solicitudes
PENDIENTES contra `snapshot_servidor` y actualice `cola_sync` con
RECHAZADO / CONFLICTO / SIMULADO_APROBADO. Rojo si el producto no existe,
está eliminado, no disponible o no alcanza el stock; amarillo si cambió el
precio; verde si todo coincide. No evalúes las ya resueltas.”

**Qué acepté:** la idea de agrupar por solicitud y usar `CASE` con
prioridad rojo > amarillo > verde; el `LEFT JOIN` a `snapshot_servidor` y
la comparación de precio en centavos.

**Qué corregí:** la IA propuso `SUM(i.cantidad > s.stock)` sin manejar
`NULL` del `LEFT JOIN`; se cambió a `SUM(CASE WHEN ... THEN 1 ELSE 0 END)`
y se agregó el caso “solicitud sin ítems”. También se agregó
`WHERE estado = 'PENDIENTE'` para que repetir la simulación no reevalúe.
La IA proponía evaluar todas las filas y luego filtrar; se descartó porque
podía cambiar el estado de solicitudes ya resueltas.

**Verificación:** C5 verde, C3 y C4 rojos, C2 amarillo, C6 `changes() = 0`
en la segunda corrida. Evidencia en `docs/evidencias/casos_c2_c6.txt`.

---

## Entrada 3 — Code review de los scripts de la cursada

**Qué le pedí:** “Revisá `schema.sql`, `data.sql`, `objects.sql`,
`queries.sql`, `transacciones.sql` y `optimizacion_parte2.sql`. Para cada
hallazgo indicá archivo, problema, decisión (aceptado/corregido/descartado)
y cómo comprobarlo en la base.”

**Qué acepté:** el hallazgo de productos duplicados en `sp_crear_pedido`
(se corrigió en `sp_crear_pedido_v2.sql`), el pedido 5 con total
inconsistente (aceptado y documentado) y el índice redundante
`ix_usuario_mail_vigente` (corregido en copia con `DROP INDEX` y plan
antes/después).

**Qué descarté:** la IA propuso eliminar **todos** los índices parciales
porque “PostgreSQL puede filtrar”. Se descartó: los parciales de
`producto`/`categoria` son chicos y útiles para las consultas vigentes; el
único redundante es el de `usuario.mail`. También se descartó
reincorporar el índice de Q2: la medición de la Unidad 3 dio 0.323 ms →
0.653 ms, sin cambio de plan.

**Verificación:** `docs/evidencias/code_review.txt` con conteos antes y
después, mensajes de error y planes. La prueba positiva de v2 se hizo
dentro de `BEGIN … ROLLBACK`.

---

## Entrada 4 — Casos C2 a C6

**Qué le pedí:** “Armá los casos C2 a C6 con borradores y cambios en el
servidor de pruebas. Para cada caso, el comando, el resultado y una
explicación. Al final, una consulta que muestre que PostgreSQL no cambió.”

**Qué acepté:** la secuencia de preparar el borrador, cambiar el servidor,
exportar una instantánea nueva, importarla y correr el semáforo. También
acepté la idea de usar snapshots separados (`snapshot_c2.csv`,
`snapshot_c4.csv`) para que cada caso sea reproducible.

**Qué descarté:** la IA propuso hacer toda la simulación en Python. Se
descartó porque el enunciado permite SQL puro y el semáforo debía quedar
en `semaforo.sql`; Python solo se usó para orquestar la evidencia, no para
decidir el resultado. También se descartó reutilizar el mismo UUID para la
segunda solicitud de C2: el caso pide una solicitud **nueva**.

**Verificación:** `docs/evidencias/casos_c2_c6.txt`; los conteos de
PostgreSQL antes y después son `5 / 9 / 350 / 33300.00 / 5`.

---

## Entrada 5 — README y defensa

**Qué le pedí:** “Escribí el orden para crear todo desde cero en Windows,
con PostgreSQL 16+ y SQLite 3.37+, y un guion de defensa de 10 minutos.”

**Qué acepté:** la estructura del README (PostgreSQL → CSV → SQLite →
pruebas → casos → verificación) y el guion de defensa (mapa, caso en vivo,
hallazgo de IA).

**Qué corregí:** la IA usaba `cp` y rutas de Linux; se agregaron las
variantes de PowerShell y la aclaración de ejecutar `sqlite3` desde
`movil/` para que `.import` encuentre `servidor_snapshot.csv`. También se
corrigió el orden: primero se exporta la instantánea y después se carga
`producto_cache`; no al revés.

**Verificación:** se siguió el README desde una base vacía y se generaron
`foodstore_movil.db` y la evidencia de los casos sin pasos faltantes.

---

## Balance

| Tipo de intervención | Cantidad | Ejemplo |
|---|---:|---|
| Generado y aceptado con correcciones | 5 | esquema, semáforo, casos, README, code review |
| Descartado con fundamento | 3 | todos los parciales, simulador Python, índice Q2 |
| Verificado en la base | 5 | C1, C2–C6, duplicados, índice, contraseñas |

Ninguna salida de IA se ejecutó sin leerla y probarla. Lo que no se pudo
verificar (prueba concurrente de deadlock) se informa como tal en
`docs/code_review.md`.
