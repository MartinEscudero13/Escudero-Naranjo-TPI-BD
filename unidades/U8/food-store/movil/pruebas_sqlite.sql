-- =====================================================================
-- Food Store — TP8 · Unidad 8
-- Pruebas de la base de la tablet (consigna 1.c)
--
-- Requisitos: haber ejecutado schema_sqlite.sql, importado el snapshot
-- y cargado producto_cache (ver README).
--
-- Ejecutar con:  sqlite3 foodstore_movil.db < pruebas_sqlite.sql
-- =====================================================================

PRAGMA foreign_keys = ON;

-- Base limpia de borradores para que la prueba sea repetible.
DELETE FROM cola_sync;
DELETE FROM item_borrador;
DELETE FROM pedido_borrador;

-- =====================================================================
-- 1. Borrador completo con BEGIN … COMMIT
-- =====================================================================
BEGIN;
    INSERT INTO pedido_borrador (id_local, usuario, forma_pago)
    VALUES ('11111111-1111-4111-8111-111111111111', 'cliente-1', 'EFECTIVO');

    INSERT INTO item_borrador
        (id_local, producto_id, cantidad, precio_centavos_visto)
    VALUES
        ('11111111-1111-4111-8111-111111111111', 1, 2, 320000),
        ('11111111-1111-4111-8111-111111111111', 7, 1, 180000);

    INSERT INTO cola_sync (solicitud_uuid, id_local, estado)
    VALUES ('aaaaaaaa-1111-4111-8111-111111111111',
            '11111111-1111-4111-8111-111111111111', 'PENDIENTE');
COMMIT;

SELECT '1) borrador completo confirmado' AS prueba,
       (SELECT count(*) FROM pedido_borrador) AS borradores,
       (SELECT count(*) FROM item_borrador)   AS items,
       (SELECT count(*) FROM cola_sync)       AS solicitudes;

-- =====================================================================
-- 2. Misma operación, pero deshecha con ROLLBACK
-- =====================================================================
SELECT '2) antes del ROLLBACK' AS momento,
       (SELECT count(*) FROM pedido_borrador) AS borradores,
       (SELECT count(*) FROM item_borrador)   AS items,
       (SELECT count(*) FROM cola_sync)       AS solicitudes;

BEGIN;
    INSERT INTO pedido_borrador (id_local, usuario, forma_pago)
    VALUES ('22222222-2222-4222-8222-222222222222', 'cliente-2', 'TARJETA');

    INSERT INTO item_borrador
        (id_local, producto_id, cantidad, precio_centavos_visto)
    VALUES ('22222222-2222-4222-8222-222222222222', 4, 3, 70000);

    INSERT INTO cola_sync (solicitud_uuid, id_local, estado)
    VALUES ('bbbbbbbb-2222-4222-8222-222222222222',
            '22222222-2222-4222-8222-222222222222', 'PENDIENTE');

    SELECT '2) dentro de la transacción (visible)' AS momento,
           (SELECT count(*) FROM pedido_borrador) AS borradores,
           (SELECT count(*) FROM item_borrador)   AS items,
           (SELECT count(*) FROM cola_sync)       AS solicitudes;
ROLLBACK;

SELECT '2) después del ROLLBACK (volvió al estado anterior)' AS momento,
       (SELECT count(*) FROM pedido_borrador) AS borradores,
       (SELECT count(*) FROM item_borrador)   AS items,
       (SELECT count(*) FROM cola_sync)       AS solicitudes;

-- =====================================================================
-- 3. Caso C1: catálogo disponible sin conectarse al servidor
-- =====================================================================
-- Esta consulta solo lee producto_cache; no hay ninguna conexión a
-- PostgreSQL ni al CSV en este momento.
SELECT '3) C1: catálogo disponible offline' AS prueba;
SELECT id, nombre, precio_centavos, stock_visto
FROM   v_catalogo_disponible
ORDER  BY nombre;

-- =====================================================================
-- 4. Caso C7: cantidad 0 y producto inexistente
-- =====================================================================
-- Se deja un borrador válido para intentar colgarle ítems inválidos.
INSERT INTO pedido_borrador (id_local, usuario, forma_pago)
VALUES ('c7000000-0000-4000-8000-000000000007', 'cliente-c7', 'EFECTIVO');

SELECT '4) C7: ítems antes de los intentos inválidos' AS prueba,
       (SELECT count(*) FROM item_borrador
        WHERE id_local = 'c7000000-0000-4000-8000-000000000007') AS items;

-- 4.a Cantidad 0: debe fallar por CHECK (cantidad > 0).
INSERT INTO item_borrador
    (id_local, producto_id, cantidad, precio_centavos_visto)
VALUES ('c7000000-0000-4000-8000-000000000007', 1, 0, 320000);

-- 4.b Producto inexistente: debe fallar por FOREIGN KEY.
INSERT INTO item_borrador
    (id_local, producto_id, cantidad, precio_centavos_visto)
VALUES ('c7000000-0000-4000-8000-000000000007', 9999, 1, 100000);

SELECT '4) C7: ítems después de los intentos inválidos (debe ser 0)' AS prueba,
       (SELECT count(*) FROM item_borrador
        WHERE id_local = 'c7000000-0000-4000-8000-000000000007') AS items;

-- No quedaron filas nuevas: los dos INSERT fueron rechazados.
SELECT '4) C7: integridad final' AS prueba,
       (SELECT count(*) FROM pedido_borrador
        WHERE id_local = 'c7000000-0000-4000-8000-000000000007') AS borrador_c7,
       (SELECT count(*) FROM item_borrador
        WHERE id_local = 'c7000000-0000-4000-8000-000000000007') AS items_c7;
