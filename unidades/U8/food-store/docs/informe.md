---
title: "TP8 · Food Store en la feria"
subtitle: "La base de la tablet y el cierre de la capa de datos"
author: "Martín Escudero y Lautaro Naranjo — Base de Datos II"
date: "Noviembre de 2026"
---

PostgreSQL 18.6 · SQLite 3.54.1 · Windows 11 · Unidad 8

> **Regla de oro:** el móvil propone, el servidor dispone. La tablet solo
> consulta y arma borradores. Precio, stock y ventas los decide PostgreSQL.
> `SIMULADO_APROBADO` no es una venta.

## 1. La base de la tablet

### 1.a Qué datos viajan

| Viaja a la tablet | No viaja |
|---|---|
| `producto.id`, `nombre` | `usuario`: nombre, apellido, mail, celular, contraseña, rol |
| `precio` convertido a **centavos** (entero) | `pedido` y `detalle_pedido` históricos |
| `stock` como **stock_visto** (fotografía) | `total`, `subtotal`, estados de pedidos |
| `disponible`, `eliminado`, `fecha_copia` | Cualquier credencial o dato personal |

Viaja solo el catálogo necesario para mostrar productos y armar un
borrador. No viajan usuarios ni historial: la tablet no necesita datos
personales y, si se pierde, no se filtran cuentas. La **fuente de verdad
es PostgreSQL**; la copia SQLite es de lectura y el precio/stock que
muestra es una fotografía con fecha. La tablet nunca descuenta stock ni
confirma una venta.

### 1.b Esquema SQLite

`schema_sqlite.sql` empieza con `PRAGMA foreign_keys = ON;` y crea cuatro
tablas `STRICT` (SQLite 3.37+):

| Tabla | Columnas mínimas | Reglas |
|---|---|---|
| `producto_cache` | id, nombre, precio_centavos, stock_visto, disponible, eliminado, fecha_copia | precio y stock enteros no negativos; flags 0/1 |
| `pedido_borrador` | id_local (UUID), usuario alias, forma_pago, fecha | forma de pago en EFECTIVO / TARJETA / TRANSFERENCIA |
| `item_borrador` | id_local, producto_id, cantidad, precio_centavos_visto | FK a las dos tablas; `cantidad > 0`; PK compuesta |
| `cola_sync` | solicitud_uuid (PK), id_local, estado, motivo | estados PENDIENTE / CONFLICTO / RECHAZADO / SIMULADO_APROBADO |

Se agregó `snapshot_servidor` como tabla de staging del CSV. El precio en
centavos evita `REAL` y redondeos; `STRICT` obliga a respetar tipos; la
baja lógica local (`eliminado = 1`) evita borrar filas que un borrador
viejo todavía referencia.

### 1.c Pruebas

`pruebas_sqlite.sql` demuestra: (1) un borrador completo con
`BEGIN … COMMIT`; (2) la misma operación deshecha con `ROLLBACK`, con
conteos que vuelven atrás; (3) **C1**, la consulta de catálogo disponible
funciona sin PostgreSQL; (4) **C7**, cantidad 0 falla por `CHECK` y
producto inexistente falla por `FOREIGN KEY`, sin dejar filas nuevas.
Salida completa en `docs/evidencias/pruebas_sqlite.txt`.

## 2. Sincronizar y resolver

### 2.a La instantánea

En PostgreSQL de pruebas se creó `v_snapshot_movil`:

```sql
SELECT p.id AS producto_id, p.nombre,
       (p.precio * 100)::BIGINT AS precio_centavos,
       p.stock, p.disponible, p.eliminado, CURRENT_DATE AS fecha_copia
FROM producto p;
```

La vista incluye **todos** los productos, incluso eliminados y no
disponibles: el semáforo necesita distinguir “no existe” de “existe pero
fue dado de baja”. Se exportó con `\copy` a `servidor_snapshot.csv`
(fecha de copia 2026-11-09), se importó en `snapshot_servidor` con
`.import --csv --skip 1` y se cargó `producto_cache` con un UPSERT. En el
CSV de psql los booleanos salen `t/f`; la tabla los guarda como `TEXT` y
`recargar_catalogo.sql` los normaliza a 0/1. No se edita el CSV a mano.

### 2.b El semáforo

Solo evalúa solicitudes `PENDIENTE`. Por cada ítem, con `LEFT JOIN` a
`snapshot_servidor`:

| Color | Estado | Condición |
|---|---|---|
| Rojo | `RECHAZADO` | producto inexistente, `eliminado`, no `disponible` o `cantidad > stock` |
| Amarillo | `CONFLICTO` | no hay rojo, pero `precio_centavos_visto <> precio_centavos` |
| Verde | `SIMULADO_APROBADO` | todo coincide |

La prioridad es rojo > amarillo > verde; una solicitud sin ítems también
es roja. El `UPDATE` lleva `WHERE estado = 'PENDIENTE'`, así que repetir
la simulación no reevalúa ni cambia `evaluado_en`. El semáforo **no
escribe en PostgreSQL**.

### 2.c Los casos C2 a C6

| Caso | Preparación | Resultado | Explicación |
|---|---|---|---|
| **C5** | borrador de Muzzarella x2 a 320000 | `SIMULADO_APROBADO` | todo coincide con la instantánea |
| **C3** | Napolitana: stock 10, cantidad 11 | `RECHAZADO` | `stock insuficiente: pide 11, hay 10` |
| **C2** | Fugazzeta a 350000; el servidor sube a 390000 | `CONFLICTO` → luego `SIMULADO_APROBADO` | el cliente acepta 390000 y envía una solicitud nueva con otro UUID |
| **C4** | Jamón y queso; el servidor lo da de baja lógica | `RECHAZADO` | la fila local queda con `eliminado = 1`, pero no aparece en `v_catalogo_disponible` |
| **C6** | reenviar el mismo `solicitud_uuid` | error de PK; `changes() = 0` | la PK evita duplicados y el semáforo no reevalúa; en producción la protección real va en el servidor, con el UUID como *idempotency key* y la misma respuesta ante un reintento |

Cada caso se preparó con el script `movil/casos/Cx_*.sql`, se exportó una
instantánea nueva (`snapshots/snapshot_c2.csv`, `snapshot_c4.csv`) y se
corrió `semaforo.sql`. La salida completa está en
`docs/evidencias/casos_c2_c6.txt`.

**PostgreSQL no cambió.** Antes y después de todos los casos:

```text
pedidos | detalles | stock_total | total_vigente | ultimo_pedido_id
      5 |        9 |         350 |      33300.00 |               5
```

Los cambios de precio (C2) y la baja lógica (C4) son preparaciones
deliberadas del servidor; no alteraron el conteo de pedidos ni el stock.

## 3. Integrar y revisar

### 3.a Mapa de la capa de datos

| Motor | Qué guarda | Quién manda |
|---|---|---|
| **PostgreSQL** | catálogo, usuarios, pedidos, detalles, stock, precios, totales; triggers y `sp_crear_pedido` | **Fuente de verdad.** Decide precio, stock y venta. |
| **MongoDB (U7)** | colección `foodstore_nosql.pedidos`: pedido con cliente y líneas embebidas, para consultas y análisis | Copia derivada de PostgreSQL. No manda; se puede reconstruir. |
| **SQLite** | copia del catálogo, borradores locales y cola de sincronización | Solo manda sobre el `id_local` del borrador y el estado de la cola. Nunca sobre precio, stock ni ventas. |

La dirección es PostgreSQL → MongoDB / SQLite. La tablet nunca escribe en
el servidor; el máximo que hace es proponer un borrador.

### 3.b Plan de mantenimiento

- **Qué se respalda y cómo se prueba:** `pg_dump` diario de `foodstore` +
  archivo WAL para PITR; copia completa semanal. La restauración se prueba
  en `foodstore_restore_test` con `pg_restore` y las consultas de
  validación de la Unidad 6 (conteos, totales, stock, claves). SQLite no
  se respalda como fuente de verdad: los borradores son efímeros y la cola
  se puede reenviar; sí se versiona el CSV de instantánea.
- **Si se restaura un backup viejo de PostgreSQL:** las tablets deben
  congelarse, descartar la caché, recargar el catálogo y volver a evaluar
  la cola como `PENDIENTE`. Un `SIMULADO_APROBADO` no es una venta, así
  que no hay que “deshacerlo”; las ventas confirmadas después del backup
  se pierden y se reconstruyen con la cola local, los logs de la
  aplicación y los comprobantes. Para evitarlo se usa PITR y un
  procedimiento de incidente.
- **Quién revisa `CONFLICTO`/`RECHAZADO`:** el encargado de turno al
  cierre del día, con SLA de 24 h; el administrador revisa métricas y
  casos viejos una vez por semana. Se registra motivo, antigüedad y valor.

### 3.c Code review con IA

OpenCode (agente Plan) revisó los scripts de la cursada. La tabla completa
está en `docs/code_review.md`; la evidencia, en
`docs/evidencias/code_review.txt`.

| # | Unidad | Hallazgo | Decisión | Cómo se comprobó |
|---|---|---|---|---|
| 1 | U1/U2 | `sp_crear_pedido` no valida productos duplicados | **Corregido** en `sp_crear_pedido_v2.sql` | original: error de `UNIQUE`; v2: `El pedido tiene productos duplicados: 1`; conteos `5/9/350` |
| 2 | U2 | pedido 5: `total = 700` y ninguna línea vigente | **Aceptado y documentado** | `calcular_total_pedido(5) = 0.00` |
| 3 | U3 | `ix_usuario_mail_vigente` redundante con `UNIQUE(mail)` | **Corregido en copia** | plan 0.134 ms → 0.080 ms; usa `usuario_mail_key` |
| 4 | U3 | índice de Q2 sin mejora | **Descartado con medición** | 0.323 ms → 0.653 ms, mismo plan (`planes/q2_*.txt`) |
| 5 | U5 | contraseñas de seed no son hashes reales | **Aceptado; fuera de alcance** | longitudes 7–11, valores `hash_*` |
| 6 | U1/U2 | `queries.sql` mezcla DML y SELECT, no idempotente | **Descartado con fundamento** | segunda corrida: `UNIQUE categoria_nombre_key` |

**Desarrollo de los tres principales.** (1) El procedimiento original
inserta el pedido y la primera línea, y recién en la segunda línea
duplicada falla por `UNIQUE(pedido_id, producto_id)`; la transacción
revierte, pero el mensaje es técnico. `sp_crear_pedido_v2` valida el JSON
antes de tocar tablas y, además, ordena los locks por `producto_id` para
evitar deadlocks. (2) El pedido 5 del seed está dado de baja lógica con su
línea eliminada; el total materializado quedó en 700.00 y la suma de
líneas vigentes es 0.00. Se acepta porque el pedido existe para probar
HU-PED-04; se documenta como deuda de calidad. (3) El índice parcial de
`usuario.mail` no aporta: el `UNIQUE` global cubre la búsqueda y, al
quitarlo, el plan usa `usuario_mail_key` con igual o mejor tiempo. Se
eliminó en la copia y se restauró después de la prueba.

El hallazgo 4 se **descartó con fundamento**: la medición de la Unidad 3
mostró que el índice parcial de Q2 no cambiaba el plan y agregaba costo de
escritura. El hallazgo 6 también se descartó: el enunciado pide una
consulta por historia de usuario, incluidas altas y bajas; el README
indica correr el script después de resetear la base.

## 4. Kiro, bitácora y defensa

- **Kiro:** `requirements.md` tiene cuatro requisitos EARS, cada uno con
  su caso (C2, C3/C4, C5, C6); `design.md` y `tasks.md` documentan el
  diseño y el orden de generación.
- **Bitácora:** `bitacora_ia.md` tiene cinco entradas con lo pedido, lo
  aceptado, lo descartado y la verificación. `DUIA.md` declara el uso de
  OpenCode y Kiro, sin datos personales.
- **README:** orden completo para crear PostgreSQL, exportar el CSV, crear
  SQLite, correr pruebas, casos y verificación.
- **Defensa:** `defensa.md` propone 10 minutos: mapa de motores, C2 en
  vivo y el hallazgo de duplicados.

## 5. Conclusión

La tablet quedó con una base SQLite `STRICT`, centavos enteros, FK activas
y transacciones probadas. El semáforo resuelve C2–C6 sin escribir en
PostgreSQL y es idempotente por UUID. PostgreSQL conserva sus 5 pedidos,
9 detalles y stock 350. El code review dejó dos correcciones probadas, dos
hallazgos aceptados y dos descartados con fundamento. La regla de oro se
cumple: la tablet propone, el servidor dispone.
