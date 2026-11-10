-- =====================================================================
-- Caso C2 — borrador con el precio que ve el cliente
-- Producto 2 (Fugazzeta) a 350000 centavos ($3.500,00).
-- Luego el servidor sube el precio y se corre el semáforo: CONFLICTO.
-- =====================================================================
PRAGMA foreign_keys = ON;

INSERT INTO pedido_borrador (id_local, usuario, forma_pago)
VALUES ('c2000000-0000-4000-8000-000000000002', 'cliente-c2', 'TRANSFERENCIA');

INSERT INTO item_borrador
    (id_local, producto_id, cantidad, precio_centavos_visto)
VALUES ('c2000000-0000-4000-8000-000000000002', 2, 1, 350000);

INSERT INTO cola_sync (solicitud_uuid, id_local, estado)
VALUES ('c2a00000-0000-4000-8000-00000000002a',
        'c2000000-0000-4000-8000-000000000002', 'PENDIENTE');

SELECT 'C2 preparado' AS caso, 350000 AS precio_visto;
