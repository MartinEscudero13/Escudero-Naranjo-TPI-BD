-- =====================================================================
-- Caso C4 — borrador con un producto que después se da de baja
-- Producto 5 (Jamón y queso), precio 650000 centavos.
-- Luego el servidor aplica baja lógica y se corre el semáforo:
-- RECHAZADO. Al recargar el catálogo, la fila local queda, pero marcada.
-- =====================================================================
PRAGMA foreign_keys = ON;

INSERT INTO pedido_borrador (id_local, usuario, forma_pago)
VALUES ('c4000000-0000-4000-8000-000000000004', 'cliente-c4', 'EFECTIVO');

INSERT INTO item_borrador
    (id_local, producto_id, cantidad, precio_centavos_visto)
VALUES ('c4000000-0000-4000-8000-000000000004', 5, 1, 65000);

INSERT INTO cola_sync (solicitud_uuid, id_local, estado)
VALUES ('c4000000-0000-4000-8000-0000000000a4',
        'c4000000-0000-4000-8000-000000000004', 'PENDIENTE');

SELECT 'C4 preparado' AS caso, 'producto 5 antes de la baja' AS detalle;
