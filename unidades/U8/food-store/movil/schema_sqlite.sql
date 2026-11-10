-- =====================================================================
-- Food Store — TP8 · Unidad 8
-- Esquema de la base local de la tablet (SQLite 3.37+)
--
-- Regla de oro: el móvil propone, el servidor dispone.
-- Esta base SOLO guarda:
--   * una copia de lectura del catálogo (producto_cache),
--   * borradores de pedido armados sin señal (pedido_borrador / item_borrador),
--   * la cola de solicitudes que se enviarán al servidor (cola_sync).
--
-- No hay usuarios, mails, contraseñas ni pedidos confirmados. El precio
-- y el stock son una fotografía: la tablet nunca los modifica en el
-- servidor ni confirma una venta.
--
-- Ejecutar con:  sqlite3 foodstore_movil.db < schema_sqlite.sql
-- =====================================================================

-- SQLite exige activar las claves foráneas en cada conexión.
PRAGMA foreign_keys = ON;

-- Limpieza para poder recrear la base desde cero durante el desarrollo.
DROP VIEW  IF EXISTS v_evaluacion_solicitud;
DROP VIEW  IF EXISTS v_evaluacion_item;
DROP VIEW  IF EXISTS v_catalogo_disponible;
DROP TABLE IF EXISTS cola_sync;
DROP TABLE IF EXISTS item_borrador;
DROP TABLE IF EXISTS pedido_borrador;
DROP TABLE IF EXISTS producto_cache;
DROP TABLE IF EXISTS snapshot_servidor;

-- ---------------------------------------------------------------------
-- 1. Instantánea del servidor (staging del CSV)
-- ---------------------------------------------------------------------
-- Se importa con .import desde la CLI de sqlite3. Los booleanos llegan
-- como 't'/'f' (formato CSV de psql), por eso se guardan como TEXT y se
-- validan explícitamente. No es una tabla de negocio: es la foto que se
-- comparará contra los borradores.
CREATE TABLE snapshot_servidor (
    producto_id      INTEGER PRIMARY KEY,
    nombre           TEXT    NOT NULL,
    precio_centavos  INTEGER NOT NULL CHECK (precio_centavos >= 0),
    stock            INTEGER NOT NULL CHECK (stock >= 0),
    disponible       TEXT    NOT NULL CHECK (disponible IN ('t', 'f', '0', '1')),
    eliminado        TEXT    NOT NULL CHECK (eliminado  IN ('t', 'f', '0', '1')),
    fecha_copia      TEXT
) STRICT;

-- ---------------------------------------------------------------------
-- 2. Catálogo cacheado en la tablet
-- ---------------------------------------------------------------------
-- Es la única tabla de catálogo que consulta la interfaz. Se recarga
-- desde snapshot_servidor; las filas que desaparecen del servidor NO se
-- borran: se marcan eliminado = 1 para no romper borradores históricos.
CREATE TABLE producto_cache (
    id               INTEGER PRIMARY KEY,
    nombre           TEXT    NOT NULL CHECK (length(trim(nombre)) > 0),
    precio_centavos  INTEGER NOT NULL CHECK (precio_centavos >= 0),
    stock_visto      INTEGER NOT NULL CHECK (stock_visto >= 0),
    disponible       INTEGER NOT NULL DEFAULT 1 CHECK (disponible IN (0, 1)),
    eliminado        INTEGER NOT NULL DEFAULT 0 CHECK (eliminado  IN (0, 1)),
    fecha_copia      TEXT    NOT NULL DEFAULT (datetime('now'))
) STRICT;

-- ---------------------------------------------------------------------
-- 3. Borrador de pedido (cabecera)
-- ---------------------------------------------------------------------
-- id_local es un UUID generado en la tablet. usuario es un alias local
-- (por ejemplo 'cliente-1'), NO el mail ni el nombre real de una persona.
CREATE TABLE pedido_borrador (
    id_local    TEXT PRIMARY KEY CHECK (length(id_local) = 36),
    usuario     TEXT NOT NULL CHECK (length(trim(usuario)) > 0),
    forma_pago  TEXT NOT NULL CHECK (forma_pago IN ('EFECTIVO', 'TARJETA', 'TRANSFERENCIA')),
    fecha       TEXT NOT NULL DEFAULT (datetime('now'))
) STRICT;

-- ---------------------------------------------------------------------
-- 4. Ítems del borrador
-- ---------------------------------------------------------------------
-- La clave primaria compuesta impide dos líneas del mismo producto en un
-- borrador (el servidor tiene UNIQUE(pedido_id, producto_id)). El precio
-- visto queda congelado para detectar cambios posteriores en el servidor.
CREATE TABLE item_borrador (
    id_local                TEXT    NOT NULL REFERENCES pedido_borrador(id_local)
                                      ON DELETE CASCADE,
    producto_id             INTEGER NOT NULL REFERENCES producto_cache(id)
                                      ON DELETE RESTRICT,
    cantidad                INTEGER NOT NULL CHECK (cantidad > 0),
    precio_centavos_visto   INTEGER NOT NULL CHECK (precio_centavos_visto >= 0),
    PRIMARY KEY (id_local, producto_id)
) STRICT;

-- ---------------------------------------------------------------------
-- 5. Cola de sincronización
-- ---------------------------------------------------------------------
-- Una fila por intento de envío. solicitud_uuid es la clave de
-- idempotencia: reenviar el mismo UUID debe fallar por PK, no duplicar.
CREATE TABLE cola_sync (
    solicitud_uuid  TEXT PRIMARY KEY CHECK (length(solicitud_uuid) = 36),
    id_local        TEXT NOT NULL REFERENCES pedido_borrador(id_local)
                            ON DELETE CASCADE,
    estado          TEXT NOT NULL DEFAULT 'PENDIENTE'
                    CHECK (estado IN ('PENDIENTE', 'CONFLICTO',
                                      'RECHAZADO', 'SIMULADO_APROBADO')),
    motivo          TEXT,
    creado_en       TEXT NOT NULL DEFAULT (datetime('now')),
    evaluado_en     TEXT
) STRICT;

-- ---------------------------------------------------------------------
-- 6. Vistas de consulta
-- ---------------------------------------------------------------------

-- C1: catálogo disponible sin conectarse al servidor.
CREATE VIEW v_catalogo_disponible AS
SELECT id, nombre, precio_centavos, stock_visto
FROM   producto_cache
WHERE  disponible = 1
  AND  eliminado  = 0
ORDER  BY nombre;

-- Evaluación ítem por ítem. Se usa en el semáforo (consigna 2.b).
CREATE VIEW v_evaluacion_item AS
SELECT
    c.solicitud_uuid,
    c.id_local,
    i.producto_id,
    i.cantidad,
    i.precio_centavos_visto,
    s.precio_centavos AS precio_servidor,
    s.stock           AS stock_servidor,
    CASE
        WHEN s.producto_id IS NULL THEN 'producto inexistente'
        WHEN s.eliminado IN ('t', '1') THEN 'producto dado de baja'
        WHEN s.disponible IN ('f', '0') THEN 'producto no disponible'
        WHEN i.cantidad > s.stock THEN
             'stock insuficiente: pide ' || i.cantidad || ', hay ' || s.stock
    END AS motivo_rojo,
    CASE
        WHEN s.producto_id IS NOT NULL
         AND i.precio_centavos_visto <> s.precio_centavos
        THEN 'precio cambió de ' || i.precio_centavos_visto ||
             ' a ' || s.precio_centavos
    END AS motivo_amarillo
FROM cola_sync c
JOIN item_borrador i     ON i.id_local = c.id_local
LEFT JOIN snapshot_servidor s ON s.producto_id = i.producto_id
WHERE c.estado = 'PENDIENTE';

-- Agregación por solicitud: el rojo gana sobre el amarillo y el verde.
CREATE VIEW v_evaluacion_solicitud AS
SELECT
    solicitud_uuid,
    COUNT(*)                                      AS items,
    SUM(motivo_rojo IS NOT NULL)                  AS items_rojo,
    SUM(motivo_amarillo IS NOT NULL)              AS items_amarillo,
    group_concat(motivo_rojo, '; ')               AS detalle_rojo,
    group_concat(motivo_amarillo, '; ')           AS detalle_amarillo
FROM v_evaluacion_item
GROUP BY solicitud_uuid;
