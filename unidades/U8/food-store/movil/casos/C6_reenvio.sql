-- =====================================================================
-- Caso C6 — reenviar la misma solicitud (mismo UUID)
-- La PK de cola_sync debe rechazar el duplicado. Además, correr el
-- semáforo otra vez no debe reevaluar filas ya resueltas.
-- =====================================================================
PRAGMA foreign_keys = ON;

-- Este INSERT debe fallar con:
--   UNIQUE constraint failed: cola_sync.solicitud_uuid
INSERT INTO cola_sync (solicitud_uuid, id_local, estado)
VALUES ('c5000000-0000-4000-8000-0000000000a5',
        'c5000000-0000-4000-8000-000000000005', 'PENDIENTE');

SELECT 'C6: la solicitud duplicada sigue existiendo una sola vez' AS caso,
       count(*) AS filas
FROM   cola_sync
WHERE  solicitud_uuid = 'c5000000-0000-4000-8000-0000000000a5';

-- La protección real en un sistema de verdad no es solo la PK local:
-- el servidor debe registrar el UUID de la solicitud (idempotency key)
-- y devolver la misma respuesta si llega repetida, para que un reintento
-- de red no cree dos pedidos.
