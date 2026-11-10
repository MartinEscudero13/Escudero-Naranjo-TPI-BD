-- =====================================================================
-- Food Store — TP8 · Code review (Unidad 1/2)
-- Mejora propuesta: sp_crear_pedido_v2
--
-- Hallazgo 1 (corregido):
--   El procedimiento original no valida productos duplicados en el JSON.
--   Un carrito con dos líneas del mismo producto llega hasta el INSERT y
--   falla por UNIQUE(pedido_id, producto_id) con un mensaje técnico.
--   v2 valida antes de insertar y devuelve un error de negocio claro.
--
-- Hallazgo 5 (corregido):
--   El original toma los locks FOR UPDATE en el orden del JSON. Dos
--   pedidos con los mismos productos en orden inverso pueden deadlockear.
--   v2 ordena los ítems por producto_id antes de bloquear, un orden
--   determinista para todas las sesiones.
--
-- No reemplaza a sp_crear_pedido en objects.sql: se entrega como parche
-- revisado y probado para no romper la compatibilidad de las unidades
-- anteriores. En una próxima iteración se reemplaza el nombre.
-- =====================================================================

CREATE OR REPLACE PROCEDURE sp_crear_pedido_v2(
    p_usuario_id BIGINT,
    p_forma_pago forma_pago,
    p_items      JSONB
) AS $$
DECLARE
    v_pedido_id   BIGINT;
    v_item        JSONB;
    v_producto_id BIGINT;
    v_cantidad    INTEGER;
    v_stock       INTEGER;
    v_disponible  BOOLEAN;
    v_duplicado   BIGINT;
BEGIN
    IF p_items IS NULL OR jsonb_array_length(p_items) = 0 THEN
        RAISE EXCEPTION 'El pedido debe tener al menos un ítem';
    END IF;

    -- Hallazgo 1: detectar productos repetidos antes de tocar tablas.
    SELECT (elem->>'producto_id')::BIGINT
    INTO   v_duplicado
    FROM   jsonb_array_elements(p_items) AS elem
    GROUP  BY 1
    HAVING count(*) > 1
    LIMIT  1;

    IF v_duplicado IS NOT NULL THEN
        RAISE EXCEPTION 'El pedido tiene productos duplicados: %', v_duplicado;
    END IF;

    IF NOT EXISTS (SELECT 1 FROM usuario
                   WHERE id = p_usuario_id AND eliminado = FALSE) THEN
        RAISE EXCEPTION 'Usuario % inexistente o eliminado', p_usuario_id;
    END IF;

    INSERT INTO pedido(usuario_id, forma_pago)
    VALUES (p_usuario_id, p_forma_pago)
    RETURNING id INTO v_pedido_id;

    -- Hallazgo 5: orden determinista de locks (por producto_id).
    FOR v_item IN
        SELECT elem
        FROM   jsonb_array_elements(p_items) AS elem
        ORDER  BY (elem->>'producto_id')::BIGINT
    LOOP
        v_producto_id := (v_item->>'producto_id')::BIGINT;
        v_cantidad    := (v_item->>'cantidad')::INTEGER;

        IF v_cantidad IS NULL OR v_cantidad <= 0 THEN
            RAISE EXCEPTION 'Cantidad inválida (%) para producto %',
                            v_cantidad, v_producto_id;
        END IF;

        SELECT stock, disponible INTO v_stock, v_disponible
        FROM   producto
        WHERE  id = v_producto_id AND eliminado = FALSE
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
END;
$$ LANGUAGE plpgsql;
