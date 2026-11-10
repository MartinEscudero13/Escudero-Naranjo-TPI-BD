# Requisitos — Food Store TP8 (Kiro / EARS)

**Proyecto:** Food Store · tablet sin señal y sincronización con PostgreSQL  
**Alcance:** base SQLite de la tablet, instantánea del servidor y semáforo
de sincronización. No incluye app móvil, interfaz ni API.

## Contexto

La tablet del food truck trabaja en una feria sin señal. Guarda una copia
de lectura del catálogo y arma borradores de pedido. Cuando recupera la
conexión, envía cada borrador como una solicitud con un UUID. El servidor
PostgreSQL es la única fuente de verdad de precio, stock y ventas.

## Glosario

| Término | Significado |
|---|---|
| Instantánea | CSV generado desde `v_snapshot_movil` con el catálogo y el stock vistos |
| Borrador | Pedido local con `id_local` (UUID), usuario alias, forma de pago e ítems |
| Solicitud | Fila de `cola_sync` identificada por `solicitud_uuid` (UUID) |
| Semáforo | Regla que asigna `RECHAZADO`, `CONFLICTO` o `SIMULADO_APROBADO` |
| SIMULADO_APROBADO | Veredicto local; **no** es una venta ni crea un pedido en PostgreSQL |

---

## REQ-01 — Conflicto de precio

**WHEN** una solicitud está en estado `PENDIENTE`, ningún ítem tiene un
problema rojo y al menos un ítem tiene un `precio_centavos_visto` distinto
del `precio_centavos` de la instantánea,  
**THE SYSTEM SHALL** marcar la solicitud como `CONFLICTO` y registrar en
`motivo` el precio visto y el precio del servidor.

**Caso que lo prueba:** C2.  
**Criterio de aceptación:** después de subir el precio en PostgreSQL y
exportar/importar una instantánea nueva, el semáforo deja la solicitud en
`CONFLICTO` con un motivo que contiene `precio cambió de 350000 a 390000`.
Cuando el cliente acepta el precio, se actualiza el ítem a 390000 y una
solicitud nueva (UUID distinto) da `SIMULADO_APROBADO`.

---

## REQ-02 — Rechazo por problema rojo

**WHEN** una solicitud está en estado `PENDIENTE` y al menos un ítem
referencia un producto inexistente, dado de baja lógica, no disponible o
con cantidad mayor al stock de la instantánea,  
**THE SYSTEM SHALL** marcar la solicitud como `RECHAZADO`, registrar el
motivo concreto y **no** modificar ninguna fila de PostgreSQL.

**Casos que lo prueban:** C3 (stock 10, cantidad 11) y C4 (producto 5 dado
de baja lógica).  
**Criterio de aceptación:** C3 queda `RECHAZADO` con
`stock insuficiente: pide 11, hay 10`; C4 queda `RECHAZADO` con
`producto dado de baja`. En C4, al recargar el catálogo, la fila de
`producto_cache` sigue existiendo con `eliminado = 1`, pero no aparece en
`v_catalogo_disponible`. Un borrador sin ítems también es `RECHAZADO`.

---

## REQ-03 — Aprobación simulada

**WHEN** una solicitud está en estado `PENDIENTE` y todos sus ítems
coinciden con la instantánea en existencia, disponibilidad, stock y precio,  
**THE SYSTEM SHALL** marcarla como `SIMULADO_APROBADO` y dejar constancia
de que es una simulación local, no una venta.

**Caso que lo prueba:** C5.  
**Criterio de aceptación:** la solicitud queda `SIMULADO_APROBADO` con
motivo `VERDE: productos, stock y precios coinciden con la instantánea`.
La cantidad de pedidos y el stock de PostgreSQL no cambian.

---

## REQ-04 — Idempotencia del reenvío

**WHEN** se intenta insertar una solicitud con un `solicitud_uuid` que ya
existe en `cola_sync`,  
**THE SYSTEM SHALL** rechazar la inserción por clave primaria y no
reevaluar las solicitudes ya resueltas cuando se vuelve a correr el
semáforo.

**Caso que lo prueba:** C6.  
**Criterio de aceptación:** el `INSERT` duplicado falla con
`UNIQUE constraint failed: cola_sync.solicitud_uuid`; la fila original
sigue existiendo una sola vez y su `evaluado_en` no cambia. Una segunda
corrida del semáforo devuelve `changes() = 0`.

> **Nota de producción:** la PK local evita duplicados en la tablet, pero
> la protección real debe estar en el servidor: registrar el
> `solicitud_uuid` como *idempotency key* y devolver la misma respuesta
> ante un reintento de red. Así un reintento no crea dos pedidos.
