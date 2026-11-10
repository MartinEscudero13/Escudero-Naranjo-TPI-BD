-- =====================================================================
-- Food Store — TP8 · Unidad 8
-- Semáforo de sincronización (SQLite)
--
-- Compara SOLO las solicitudes en estado PENDIENTE contra la última
-- instantánea del servidor (snapshot_servidor) y escribe el veredicto
-- en cola_sync:
--
--   ROJO    -> RECHAZADO          (no existe / baja / no disponible / stock)
--   AMARILLO-> CONFLICTO          (algún precio cambió)
--   VERDE   -> SIMULADO_APROBADO  (todo coincide)
--
-- No se modifica nada en PostgreSQL. SIMULADO_APROBADO NO es una venta:
-- es solo una simulación local que el servidor deberá validar después.
--
-- Idempotencia: el WHERE estado = 'PENDIENTE' hace que repetir la
-- simulación no reevalúe ni cambie filas ya resueltas.
--
-- La comparación ítem por ítem (LEFT JOIN a snapshot_servidor) vive en
-- la vista v_evaluacion_item, definida en schema_sqlite.sql. Así el
-- semáforo reutiliza la misma regla que las consultas de diagnóstico.
-- =====================================================================

PRAGMA foreign_keys = ON;

-- ---------------------------------------------------------------------
-- 1. Caso borde: una solicitud sin ítems no puede aprobarse.
-- ---------------------------------------------------------------------
UPDATE cola_sync
SET    estado      = 'RECHAZADO',
       motivo      = 'ROJO: la solicitud no tiene ítems',
       evaluado_en = datetime('now')
WHERE  estado = 'PENDIENTE'
  AND  NOT EXISTS (
           SELECT 1
           FROM   item_borrador i
           WHERE  i.id_local = cola_sync.id_local
       );

-- ---------------------------------------------------------------------
-- 2. Regla del semáforo.
--    El orden del CASE es la prioridad: rojo > amarillo > verde.
-- ---------------------------------------------------------------------
UPDATE cola_sync
SET    estado = CASE
           WHEN ev.items_rojo > 0     THEN 'RECHAZADO'
           WHEN ev.items_amarillo > 0 THEN 'CONFLICTO'
           ELSE 'SIMULADO_APROBADO'
       END,
       motivo = CASE
           WHEN ev.items_rojo > 0
                THEN 'ROJO: ' || ev.detalle_rojo
           WHEN ev.items_amarillo > 0
                THEN 'AMARILLO: ' || ev.detalle_amarillo
           ELSE 'VERDE: productos, stock y precios coinciden con la instantánea'
       END,
       evaluado_en = datetime('now')
FROM   v_evaluacion_solicitud ev
WHERE  cola_sync.solicitud_uuid = ev.solicitud_uuid
  AND  cola_sync.estado = 'PENDIENTE';

-- ---------------------------------------------------------------------
-- 3. Evidencia de la corrida
-- ---------------------------------------------------------------------
SELECT 'solicitudes evaluadas en esta corrida' AS indicador,
       changes()                                AS cantidad;

SELECT solicitud_uuid,
       id_local,
       estado,
       motivo,
       evaluado_en
FROM   cola_sync
ORDER  BY creado_en, solicitud_uuid;

-- Si se vuelve a ejecutar este script sin nuevas solicitudes PENDIENTE,
-- changes() devuelve 0: la simulación es idempotente.
