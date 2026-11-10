# Diseño — Food Store TP8

## 1. Arquitectura

```text
PostgreSQL (fuente de verdad)
  producto, usuario, pedido, detalle_pedido
  sp_crear_pedido, triggers de stock/total
        │
        │  v_snapshot_movil  →  servidor_snapshot.csv
        ▼
SQLite (tablet, sin señal)
  snapshot_servidor  ← staging del CSV
  producto_cache     ← copia de lectura (UPSERT, baja lógica local)
  pedido_borrador
  item_borrador
  cola_sync          ← solicitudes PENDIENTE / CONFLICTO / RECHAZADO / SIMULADO_APROBADO
        │
        │  semaforo.sql (solo lee, no escribe en PostgreSQL)
        ▼
Veredicto local. SIMULADO_APROBADO no es una venta.
```

La tablet **no** tiene credenciales de PostgreSQL ni ejecuta `INSERT` sobre
`pedido`. El único canal es el CSV de la instantánea y, en un sistema real,
un endpoint de sincronización que volvería a validar todo en el servidor.

## 2. Modelo SQLite

| Tabla | Rol | Restricciones clave |
|---|---|---|
| `snapshot_servidor` | staging del CSV | `STRICT`; booleanos `TEXT` `t/f/0/1` |
| `producto_cache` | catálogo local | `precio_centavos >= 0`; `disponible/eliminado IN (0,1)` |
| `pedido_borrador` | cabecera local | `id_local` UUID; `forma_pago` en tres valores |
| `item_borrador` | líneas | FK a las dos tablas; `cantidad > 0`; PK (`id_local`, `producto_id`) |
| `cola_sync` | cola de envío | `solicitud_uuid` PK; estados acotados |

Decisiones:

- **Centavos enteros:** evita `REAL` y errores de redondeo. El servidor
  exporta `(precio * 100)::BIGINT`.
- **`STRICT`:** SQLite no valida tipos por defecto; `STRICT` obliga a
  respetar `INTEGER`/`TEXT` y falla ante datos basura.
- **Baja lógica:** `producto_cache` no borra filas; marca `eliminado = 1`.
  La PK de `item_borrador` sigue siendo válida para borradores viejos.
- **UPSERT:** `recargar_catalogo.sql` usa `ON CONFLICT(id) DO UPDATE` y
  marca como eliminados los productos que ya no vienen en la instantánea.
- **Precio congelado:** `item_borrador.precio_centavos_visto` guarda lo que
  vio el cliente; el semáforo compara contra el precio actual del snapshot.

## 3. Semáforo

Por cada ítem de una solicitud `PENDIENTE`:

```text
LEFT JOIN snapshot_servidor s ON s.producto_id = i.producto_id
  rojo  si s.producto_id IS NULL            → inexistente
  rojo  si s.eliminado  IN ('t','1')        → dado de baja
  rojo  si s.disponible IN ('f','0')        → no disponible
  rojo  si i.cantidad > s.stock             → stock insuficiente
  amarillo si i.precio_centavos_visto <> s.precio_centavos
```

Agregación por solicitud:

```text
si SUM(rojo) > 0        → RECHAZADO
si SUM(amarillo) > 0    → CONFLICTO
si no                   → SIMULADO_APROBADO
```

El rojo tiene prioridad sobre el amarillo y el verde. Una solicitud sin
ítems también es `RECHAZADO`. El `UPDATE` final lleva
`WHERE estado = 'PENDIENTE'`, por lo que repetir el script no reevalúa ni
cambia `evaluado_en`.

## 4. Idempotencia y concurrencia

- `cola_sync.solicitud_uuid` es la clave de idempotencia local.
- El semáforo es una operación de lectura + `UPDATE` local; no hay
  escritura remota.
- En producción, el servidor debe:
  1. recibir el `solicitud_uuid` y buscarlo en una tabla de idempotencia;
  2. si ya existe, devolver la misma respuesta;
  3. si no existe, validar stock/precio con `SELECT … FOR UPDATE` y crear
     el pedido real;
  4. guardar la respuesta asociada al UUID.
- La tablet nunca decrementa stock. El `stock_visto` es una fotografía,
  no una reserva.

## 5. Seguridad y datos

- No viajan usuarios, mails, contraseñas ni datos personales. El campo
  `usuario` de `pedido_borrador` es un alias local (`cliente-1`).
- El CSV y la base SQLite son de laboratorio, con datos ficticios.
- En producción, la comunicación tablet-servidor debe ir por TLS y el
  servidor debe autenticar el dispositivo; el CSV manual es solo para el TP.

## 6. Pruebas

| Nivel | Archivo | Qué cubre |
|---|---|---|
| Unitario SQLite | `movil/pruebas_sqlite.sql` | COMMIT/ROLLBACK, C1, C7 |
| Integración | `movil/semaforo.sql` + `movil/casos/C*.sql` | C2–C6 |
| Servidor | `servidor/verificar_sin_cambios.sql` | conteos y stock intactos |
| Code review | `servidor/mejoras/*.sql` | duplicados y orden de locks |

## 7. Fuera de alcance

- App móvil, pantalla, API HTTP y autenticación real.
- Envío automático del CSV; en el TP se simula con `sqlite3`.
- Resolución automática de conflictos: el cliente acepta o descarta el
  precio; un humano revisa la cola.
