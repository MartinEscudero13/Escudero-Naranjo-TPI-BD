-- =====================================================================
-- Caso C5 — borrador sin cambios contra la instantánea
-- Resultado esperado: SIMULADO_APROBADO
-- =====================================================================
PRAGMA foreign_keys = ON;

INSERT INTO pedido_borrador (id_local, usuario, forma_pago)
VALUES ('c5000000-0000-4000-8000-000000000005', 'cliente-c5', 'EFECTIVO');

INSERT INTO item_borrador
    (id_local, producto_id, cantidad, precio_centavos_visto)
VALUES ('c5000000-0000-4000-8000-000000000005', 1, 2, 320000);

INSERT INTO cola_sync (solicitud_uuid, id_local, estado)
VALUES ('c5000000-0000-4000-8000-0000000000a5',
        'c5000000-0000-4000-8000-000000000005', 'PENDIENTE');

SELECT 'C5 preparado' AS caso, 'PENDIENTE' AS estado_esperado;
