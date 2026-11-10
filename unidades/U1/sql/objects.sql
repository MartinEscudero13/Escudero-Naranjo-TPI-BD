-- =====================================================================
-- Martin Escudero y Lautaro Naranjo
-- Food Store — objects.sql
-- Lógica de servidor: vistas, función, disparadores y procedimiento.
-- Ejecutar después de schema.sql (y, opcionalmente, data.sql).
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Vistas obligatorias
-- ---------------------------------------------------------------------

CREATE OR REPLACE VIEW v_categorias_vigentes AS
SELECT id, nombre, descripcion
FROM   categoria
WHERE  eliminado = FALSE;

CREATE OR REPLACE VIEW v_productos_vigentes AS
SELECT p.id, p.nombre, p.precio, p.stock, p.disponible,
       c.id   AS categoria_id,
       c.nombre AS categoria
FROM   producto p
JOIN   categoria c ON c.id = p.categoria_id
WHERE  p.eliminado = FALSE AND c.eliminado = FALSE;

CREATE OR REPLACE VIEW v_pedidos_resumen AS
SELECT  ped.id,
        ped.usuario_id,
        u.nombre || ' ' || u.apellido AS usuario,
        ped.fecha, ped.estado, ped.forma_pago, ped.total
FROM    pedido ped
JOIN    usuario u ON u.id = ped.usuario_id
WHERE   ped.eliminado = FALSE;

CREATE OR REPLACE VIEW v_pedido_detalle AS
SELECT  dp.id,
        dp.pedido_id,
        pr.id AS producto_id,
        pr.nombre AS producto,
        dp.cantidad, dp.precio_unitario, dp.subtotal
FROM    detalle_pedido dp
JOIN    producto pr ON pr.id = dp.producto_id
WHERE   dp.eliminado = FALSE;

-- ---------------------------------------------------------------------
-- 2. Función de cálculo de total (analogía con Calculable.calcularTotal())
-- ---------------------------------------------------------------------

CREATE OR REPLACE FUNCTION calcular_total_pedido(p_pedido_id BIGINT)
RETURNS NUMERIC(12,2) AS $$
    SELECT COALESCE(SUM(subtotal), 0)
    FROM   detalle_pedido
    WHERE  pedido_id = p_pedido_id AND eliminado = FALSE;
$$ LANGUAGE sql STABLE;

-- ---------------------------------------------------------------------
-- 3. Triggers: subtotal y total automáticos
-- ---------------------------------------------------------------------

-- BEFORE FOR EACH ROW: valida stock disponible con bloqueo FOR UPDATE
CREATE OR REPLACE FUNCTION fn_validar_stock_detalle()
RETURNS TRIGGER AS $$
DECLARE
    v_stock INTEGER;
    v_disponible BOOLEAN;
BEGIN
    -- Bloquea la fila del producto para evitar condiciones de carrera
    SELECT stock, disponible INTO v_stock, v_disponible
    FROM producto
    WHERE id = NEW.producto_id AND eliminado = FALSE
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Producto % inexistente o eliminado', NEW.producto_id;
    END IF;

    IF NOT v_disponible THEN
        RAISE EXCEPTION 'Producto % no disponible', NEW.producto_id;
    END IF;

    IF NEW.cantidad > v_stock THEN
        RAISE EXCEPTION 'Stock insuficiente (producto %): hay %, se piden %',
                        NEW.producto_id, v_stock, NEW.cantidad;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_validar_stock_detalle
BEFORE INSERT OR UPDATE OF cantidad ON detalle_pedido
FOR EACH ROW EXECUTE FUNCTION fn_validar_stock_detalle();

-- BEFORE FOR EACH ROW: congela el precio (si no vino) y calcula el subtotal
CREATE OR REPLACE FUNCTION fn_set_subtotal()
RETURNS TRIGGER AS $$
BEGIN
    IF NEW.precio_unitario IS NULL THEN
        SELECT precio INTO NEW.precio_unitario
        FROM producto WHERE id = NEW.producto_id;
    END IF;
    NEW.subtotal := NEW.cantidad * NEW.precio_unitario;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_subtotal
BEFORE INSERT OR UPDATE ON detalle_pedido
FOR EACH ROW EXECUTE FUNCTION fn_set_subtotal();

-- AFTER FOR EACH STATEMENT: recalcula el total de los pedidos afectados
-- (una sola pasada por sentencia, apoyada en la tabla de transición)
CREATE OR REPLACE FUNCTION fn_recalcular_total()
RETURNS TRIGGER AS $$
BEGIN
    UPDATE pedido p
    SET    total = calcular_total_pedido(p.id)
    WHERE  p.id IN (SELECT pedido_id FROM afectados);
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

-- Un trigger por evento: la tabla de transición no admite declarar
-- varios eventos (INSERT y UPDATE) en un mismo CREATE TRIGGER.
CREATE TRIGGER trg_total_ins
AFTER INSERT ON detalle_pedido
REFERENCING NEW TABLE AS afectados
FOR EACH STATEMENT EXECUTE FUNCTION fn_recalcular_total();

CREATE TRIGGER trg_total_upd
AFTER UPDATE ON detalle_pedido
REFERENCING NEW TABLE AS afectados
FOR EACH STATEMENT EXECUTE FUNCTION fn_recalcular_total();

-- ---------------------------------------------------------------------
-- 3b. Validación de transiciones de estado en pedido
-- ---------------------------------------------------------------------
-- Solo se permiten: PENDIENTE->CONFIRMADO, CONFIRMADO->TERMINADO,
-- PENDIENTE->CANCELADO, CONFIRMADO->CANCELADO.
-- TERMINADO y CANCELADO son estados finales sin salidas.

CREATE OR REPLACE FUNCTION fn_validar_transicion_estado()
RETURNS TRIGGER AS $$
DECLARE
    transicion_valida BOOLEAN;
BEGIN
    IF OLD.estado = NEW.estado THEN
        RETURN NEW;
    END IF;

    transicion_valida := 
        (OLD.estado = 'PENDIENTE'  AND NEW.estado = 'CONFIRMADO') OR
        (OLD.estado = 'CONFIRMADO' AND NEW.estado = 'TERMINADO') OR
        (OLD.estado = 'PENDIENTE'  AND NEW.estado = 'CANCELADO') OR
        (OLD.estado = 'CONFIRMADO' AND NEW.estado = 'CANCELADO');

    IF NOT transicion_valida THEN
        RAISE EXCEPTION 'Transición de estado inválida: % -> %', OLD.estado, NEW.estado;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_validar_transicion_estado
BEFORE UPDATE OF estado ON pedido
FOR EACH ROW EXECUTE FUNCTION fn_validar_transicion_estado();

-- ---------------------------------------------------------------------
-- 4. Procedimiento transaccional: alta de pedido con detalles
-- ---------------------------------------------------------------------
-- Un PROCEDURE no abre transacción propia: corre dentro de la transacción
-- del llamador (la que abre CALL, o un BEGIN...COMMIT explícito). Si
-- cualquier INSERT viola una restricción, la excepción no capturada
-- aborta toda la transacción envolvente: no queda pedido ni detalles.
-- Por ítem: bloquea la fila del producto (FOR UPDATE), valida
-- disponibilidad y stock, inserta el detalle y descuenta stock.

CREATE OR REPLACE PROCEDURE sp_crear_pedido(
    p_usuario_id BIGINT,
    p_forma_pago forma_pago,
    p_items      JSONB   -- [{"producto_id":1,"cantidad":2}, ...]
) AS $$
DECLARE
    v_pedido_id   BIGINT;
    v_item        JSONB;
    v_producto_id BIGINT;
    v_cantidad    INTEGER;
    v_stock       INTEGER;
    v_disponible  BOOLEAN;
BEGIN
    IF p_items IS NULL OR jsonb_array_length(p_items) = 0 THEN
        RAISE EXCEPTION 'El pedido debe tener al menos un ítem';
    END IF;

    -- El usuario debe existir y no estar eliminado
    IF NOT EXISTS (SELECT 1 FROM usuario
                   WHERE id = p_usuario_id AND eliminado = FALSE) THEN
        RAISE EXCEPTION 'Usuario % inexistente o eliminado', p_usuario_id;
    END IF;

    INSERT INTO pedido(usuario_id, forma_pago)
    VALUES (p_usuario_id, p_forma_pago)
    RETURNING id INTO v_pedido_id;

    FOR v_item IN SELECT * FROM jsonb_array_elements(p_items) LOOP
        v_producto_id := (v_item->>'producto_id')::BIGINT;
        v_cantidad    := (v_item->>'cantidad')::INTEGER;

        IF v_cantidad IS NULL OR v_cantidad <= 0 THEN
            RAISE EXCEPTION 'Cantidad inválida (%) para producto %',
                            v_cantidad, v_producto_id;
        END IF;

        -- Bloquea la fila del producto para evitar sobreventa concurrente
        SELECT stock, disponible INTO v_stock, v_disponible
        FROM producto WHERE id = v_producto_id AND eliminado = FALSE
        FOR UPDATE;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Producto % inexistente o eliminado', v_producto_id;
        END IF;

        IF NOT v_disponible THEN
            RAISE EXCEPTION 'Producto % no disponible', v_producto_id;
        END IF;

        IF v_stock < v_cantidad THEN
            RAISE EXCEPTION 'Stock insuficiente (producto %): hay %, se piden %',
                            v_producto_id, v_stock, v_cantidad;
        END IF;

        INSERT INTO detalle_pedido(pedido_id, producto_id, cantidad)
        VALUES (v_pedido_id, v_producto_id, v_cantidad);

        UPDATE producto SET stock = stock - v_cantidad WHERE id = v_producto_id;
    END LOOP;
    -- Si alguna inserción falla, toda la transacción se revierte (rollback).
END;
$$ LANGUAGE plpgsql;

-- ---------------------------------------------------------------------
-- 5. Restricción de integridad: fecha del pedido no posterior a created_at
-- ---------------------------------------------------------------------
-- Impide que fecha (DATE) sea mayor a la fecha de creación del registro
-- (created_at::date). Usa CHECK declarativo en lugar de trigger.

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'chk_pedido_fecha_no_futura'
    ) THEN
        ALTER TABLE pedido
        ADD CONSTRAINT chk_pedido_fecha_no_futura
        CHECK (fecha <= created_at::date);
    END IF;
END $$;


