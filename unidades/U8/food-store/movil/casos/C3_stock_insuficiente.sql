-- =====================================================================
-- Caso C3 — el borrador pide más unidades de las que quedan
-- Producto 3 (Napolitana): stock visto 10, se piden 11.
-- Resultado esperado: RECHAZADO
-- =====================================================================
PRAGMA foreign_keys = ON;

INSERT INTO pedido_borrador (id_local, usuario, forma_pago)
VALUES ('c3000000-0000-4000-8000-000000000003', 'cliente-c3', 'TARJETA');

INSERT INTO item_borrador
    (id_local, producto_id, cantidad, precio_centavos_visto)
VALUES ('c3000000-0000-4000-8000-000000000003', 3, 11, 360000);

INSERT INTO cola_sync (solicitud_uuid, id_local, estado)
VALUES ('c3000000-0000-4000-8000-0000000000a3',
        'c3000000-0000-4000-8000-000000000003', 'PENDIENTE');

SELECT 'C3 preparado' AS caso, 'stock 10 / cantidad 11' AS detalle;
