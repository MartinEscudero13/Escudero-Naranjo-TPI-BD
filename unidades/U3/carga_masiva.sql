-- =====================================================================
-- Food Store — carga_masiva.sql (TP Semana 3, Parte 1)
-- Pobla copia_trabajo: 50.000 productos + 20.000 usuarios + 200.000 pedidos
-- con 2 detalles c/u (~400.000 filas en detalle_pedido).
--
-- PROTOCOLO DE SEGURIDAD (obligatorio, ver protocolo_seguridad.md):
--   1. Copia:   createdb -T foodstore copia_trabajo
--               (o rebuild schema.sql + data.sql + objects.sql si no existe)
--   2. Respaldo: pg_dump copia_trabajo > respaldo_YYYYMMDD_HHMI.sql
--   3. Ejecutar ESTE script solo contra copia_trabajo, en una transacción:
--               psql -d copia_trabajo -f carga_masiva.sql
--               El script ya abre BEGIN/COMMIT propios.
--   4. NO ejecutar contra foodstore (producción del proyecto).
--
-- Decisiones de diseño (para defensa oral):
--   - Solo generate_series, sin PL/pgSQL.
--   - Categorías 1-4 vigentes con reparto parejo ((g-1)%4)+1. Se evita id 5
--     (eliminada) para no ensuciar mediciones de vigentes.
--   - Mails 'usuario.masivo.<g>@mail.com' → respeta UNIQUE(usuario.mail).
--   - fecha = CURRENT_DATE - 0..364 → respeta chk_pedido_fecha_no_futura
--     (fecha <= created_at::date, created_at = now() por defecto).
--   - precio 500-5000, stock 0-200, cantidad 1-5 → respetan CHECKs.
--   - UNIQUE(detalle_pedido.pedido_id, producto_id): se insertan 2 detalles
--     por pedido con productos distintos (desplazamiento +17311).
--   - Triggers de detalle_pedido/pedido se deshabilitan SOLO durante la carga
--     (validación de stock, subtotal y total por statement son inviables a
--     esta escala y fallarían por stock 0). FKs se mantienen: solo se
--     deshabilitan triggers USER nombrados, no el sistema. Al final se
--     recalcula pedido.total y se rehabilitan + ANALYZE.
-- =====================================================================

BEGIN;

-- ---------------------------------------------------------------------
-- 0. Guarda de seguridad: abortar si no estamos en copia_trabajo
-- ---------------------------------------------------------------------
DO $$
BEGIN
    IF current_database() <> 'copia_trabajo' THEN
        RAISE EXCEPTION 'Bloqueo de seguridad: este script solo corre en copia_trabajo (actual: %)', current_database();
    END IF;
END $$;

-- ---------------------------------------------------------------------
-- 1. Deshabilitar triggers de carga (solo USER, FKs siguen activas)
-- ---------------------------------------------------------------------
ALTER TABLE detalle_pedido DISABLE TRIGGER trg_validar_stock_detalle;
ALTER TABLE detalle_pedido DISABLE TRIGGER trg_subtotal;
ALTER TABLE detalle_pedido DISABLE TRIGGER trg_total_ins;
ALTER TABLE detalle_pedido DISABLE TRIGGER trg_total_upd;
ALTER TABLE pedido DISABLE TRIGGER trg_validar_transicion_estado;

-- ---------------------------------------------------------------------
-- 2. 50.000 productos (ids continúan desde ~11)
-- ---------------------------------------------------------------------
INSERT INTO producto (nombre, descripcion, precio, stock, disponible, categoria_id)
SELECT 'Producto masivo ' || g,
       'Generado masivamente serie ' || g,
       500 + (floor(random() * 4501))::NUMERIC(10,2),  -- 500..5000
       (floor(random() * 201))::INTEGER,               -- 0..200
       TRUE,                                           -- disponible; stock 0 se vende igual aquí porque el trigger está off (se documenta)
       ((g - 1) % 4) + 1                               -- reparto parejo 1..4
FROM generate_series(1, 50000) AS g;

-- ---------------------------------------------------------------------
-- 3. 20.000 usuarios (mails únicos, no colisionan con data.sql)
-- ---------------------------------------------------------------------
INSERT INTO usuario (nombre, apellido, mail, celular, contrasena, rol)
SELECT 'Masivo',
       'Usuario ' || g,
       'usuario.masivo.' || g || '@mail.com',
       '261' || lpad((1000000 + g)::TEXT, 7, '0'),
       'hash_masivo_' || g,
       (CASE WHEN g % 20 = 0 THEN 'ADMIN' ELSE 'USUARIO' END)::rol
FROM generate_series(1, 20000) AS g;

-- ---------------------------------------------------------------------
-- 4. 200.000 pedidos (total = 0 provisorio, se recalcula en paso 6)
--    Asignación eficiente sin ORDER BY random() por fila: se numera a los
--    usuarios vigentes una vez (CTE) y cada pedido toma uno pseudoaleatorio
--    vía módulo con desplazamiento aleatorio. O(200k) probes, no O(200k*N).
-- ---------------------------------------------------------------------
WITH usuarios AS (
    SELECT id, ROW_NUMBER() OVER (ORDER BY id) AS rn, COUNT(*) OVER () AS n
    FROM usuario
    WHERE eliminado = FALSE
),
serie AS (
    SELECT g, 1 + (((g * 7919) + (floor(random() * 20000))::INTEGER) % (SELECT n FROM usuarios LIMIT 1))::INTEGER AS urna
    FROM generate_series(1, 200000) AS g
)
INSERT INTO pedido (fecha, estado, forma_pago, usuario_id, total)
SELECT (CURRENT_DATE - (floor(random() * 365))::INTEGER),
       (ARRAY['PENDIENTE','CONFIRMADO','TERMINADO','CANCELADO']::estado_pedido[])[1 + floor(random()*4)::INT],
       (ARRAY['TARJETA','TRANSFERENCIA','EFECTIVO']::forma_pago[])[1 + floor(random()*3)::INT],
       u.id,
       0
FROM serie s
JOIN usuarios u ON u.rn = s.urna;

-- ---------------------------------------------------------------------
-- 5. 400.000 detalles (2 por pedido, productos distintos)
--    pedido_id: los 200.000 recién creados (los de mayor id).
--    producto_id: dos funciones distintas del pedido para garantizar
--    UNIQUE(pedido_id, producto_id). precio_unitario copiado de producto.
-- ---------------------------------------------------------------------
WITH pedidos_nuevos AS (
    SELECT id, ROW_NUMBER() OVER (ORDER BY id) AS rn
    FROM pedido
    ORDER BY id DESC
    LIMIT 200000
),
productos AS (
    SELECT id, precio, ROW_NUMBER() OVER (ORDER BY id) AS rn, COUNT(*) OVER () AS n
    FROM producto
    WHERE eliminado = FALSE
),
items AS (
    -- 2 filas por pedido (lado = 0/1), cada una con cantidad propia 1..5
    SELECT pn.id AS pedido_id,
           1 + (((pn.rn * 7) + (lado * 17311)) % (SELECT n FROM productos LIMIT 1))::INTEGER AS prn,
           1 + (floor(random() * 5))::INTEGER AS cantidad
    FROM pedidos_nuevos pn
    CROSS JOIN (VALUES (0), (1)) AS v(lado)
)
INSERT INTO detalle_pedido (cantidad, precio_unitario, subtotal, pedido_id, producto_id)
SELECT i.cantidad,
       pr.precio,
       i.cantidad * pr.precio,
       i.pedido_id,
       pr.id
FROM items i
JOIN productos pr ON pr.rn = i.prn;

-- ---------------------------------------------------------------------
-- 6. Recalcular totales (reemplaza lo que harían trg_total_ins/upd)
-- ---------------------------------------------------------------------
UPDATE pedido p
SET total = COALESCE((
    SELECT SUM(dp.subtotal) FROM detalle_pedido dp
    WHERE dp.pedido_id = p.id AND dp.eliminado = FALSE
), 0)
WHERE p.id IN (SELECT id FROM pedido ORDER BY id DESC LIMIT 200000);
-- ---------------------------------------------------------------------
-- 7. Rehabilitar triggers + estadísticas para el optimizador
-- ---------------------------------------------------------------------
ALTER TABLE detalle_pedido ENABLE TRIGGER trg_validar_stock_detalle;
ALTER TABLE detalle_pedido ENABLE TRIGGER trg_subtotal;
ALTER TABLE detalle_pedido ENABLE TRIGGER trg_total_ins;
ALTER TABLE detalle_pedido ENABLE TRIGGER trg_total_upd;
ALTER TABLE pedido ENABLE TRIGGER trg_validar_transicion_estado;

ANALYZE producto;
ANALYZE usuario;
ANALYZE pedido;
ANALYZE detalle_pedido;

-- Verificación rápida (conteos esperados aproximados):
-- SELECT (SELECT count(*) FROM producto) AS prod,      -- ~50010
--        (SELECT count(*) FROM usuario) AS usu,        -- ~20005
--        (SELECT count(*) FROM pedido) AS ped,         -- ~200005
--        (SELECT count(*) FROM detalle_pedido) AS det; -- ~400009

COMMIT;
