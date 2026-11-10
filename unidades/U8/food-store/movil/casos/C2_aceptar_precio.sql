-- =====================================================================
-- Caso C2 — el cliente acepta el precio nuevo
-- Se actualiza el precio del borrador y se envía una solicitud NUEVA
-- (UUID distinto). El semáforo debe dar SIMULADO_APROBADO.
-- =====================================================================
PRAGMA foreign_keys = ON;

UPDATE item_borrador
SET    precio_centavos_visto = 390000
WHERE  id_local   = 'c2000000-0000-4000-8000-000000000002'
  AND  producto_id = 2;

INSERT INTO cola_sync (solicitud_uuid, id_local, estado)
VALUES ('c2b00000-0000-4000-8000-00000000002b',
        'c2000000-0000-4000-8000-000000000002', 'PENDIENTE');

SELECT 'C2 aceptado: precio actualizado y nueva solicitud' AS caso,
       (SELECT precio_centavos_visto FROM item_borrador
        WHERE id_local = 'c2000000-0000-4000-8000-000000000002'
          AND producto_id = 2) AS precio_aceptado;
