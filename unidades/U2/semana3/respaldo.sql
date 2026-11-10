--
-- PostgreSQL database dump
--

\restrict wKzEkNjdUb7n1v55Oyzv2zbvPUJAnDwQQVsH0eXUtngfpedGIIsMLwUjUrVieGw

-- Dumped from database version 18.6
-- Dumped by pg_dump version 18.6

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Nombre: estado_pedido; Type: TYPE; Schema: public; Usuario: postgres
--

CREATE TYPE public.estado_pedido AS ENUM (
    'PENDIENTE',
    'CONFIRMADO',
    'TERMINADO',
    'CANCELADO'
);


ALTER TYPE public.estado_pedido OWNER TO postgres;

--
-- Nombre: forma_pago; Type: TYPE; Schema: public; Usuario: postgres
--

CREATE TYPE public.forma_pago AS ENUM (
    'TARJETA',
    'TRANSFERENCIA',
    'EFECTIVO'
);


ALTER TYPE public.forma_pago OWNER TO postgres;

--
-- Nombre: rol; Type: TYPE; Schema: public; Usuario: postgres
--

CREATE TYPE public.rol AS ENUM (
    'ADMIN',
    'USUARIO'
);


ALTER TYPE public.rol OWNER TO postgres;

--
-- Nombre: calcular_total_pedido(bigint); Type: FUNCTION; Schema: public; Usuario: postgres
--

CREATE FUNCTION public.calcular_total_pedido(p_pedido_id bigint) RETURNS numeric
    LANGUAGE sql STABLE
    AS $$
    SELECT COALESCE(SUM(subtotal), 0)
    FROM   detalle_pedido
    WHERE  pedido_id = p_pedido_id AND eliminado = FALSE;
$$;


ALTER FUNCTION public.calcular_total_pedido(p_pedido_id bigint) OWNER TO postgres;

--
-- Nombre: fn_recalcular_total(); Type: FUNCTION; Schema: public; Usuario: postgres
--

CREATE FUNCTION public.fn_recalcular_total() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    UPDATE pedido p
    SET    total = calcular_total_pedido(p.id)
    WHERE  p.id IN (SELECT pedido_id FROM afectados);
    RETURN NULL;
END;
$$;


ALTER FUNCTION public.fn_recalcular_total() OWNER TO postgres;

--
-- Nombre: fn_set_subtotal(); Type: FUNCTION; Schema: public; Usuario: postgres
--

CREATE FUNCTION public.fn_set_subtotal() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF NEW.precio_unitario IS NULL THEN
        SELECT precio INTO NEW.precio_unitario
        FROM producto WHERE id = NEW.producto_id;
    END IF;
    NEW.subtotal := NEW.cantidad * NEW.precio_unitario;
    RETURN NEW;
END;
$$;


ALTER FUNCTION public.fn_set_subtotal() OWNER TO postgres;

--
-- Nombre: fn_validar_stock_detalle(); Type: FUNCTION; Schema: public; Usuario: postgres
--

CREATE FUNCTION public.fn_validar_stock_detalle() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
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
$$;


ALTER FUNCTION public.fn_validar_stock_detalle() OWNER TO postgres;

--
-- Nombre: fn_validar_transicion_estado(); Type: FUNCTION; Schema: public; Usuario: postgres
--

CREATE FUNCTION public.fn_validar_transicion_estado() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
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
$$;


ALTER FUNCTION public.fn_validar_transicion_estado() OWNER TO postgres;

--
-- Nombre: sp_crear_pedido(bigint, public.forma_pago, jsonb); Type: PROCEDURE; Schema: public; Usuario: postgres
--

CREATE PROCEDURE public.sp_crear_pedido(IN p_usuario_id bigint, IN p_forma_pago public.forma_pago, IN p_items jsonb)
    LANGUAGE plpgsql
    AS $$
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
$$;


ALTER PROCEDURE public.sp_crear_pedido(IN p_usuario_id bigint, IN p_forma_pago public.forma_pago, IN p_items jsonb) OWNER TO postgres;

SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Nombre: categoria; Type: TABLE; Schema: public; Usuario: postgres
--

CREATE TABLE public.categoria (
    id bigint NOT NULL,
    nombre character varying(80) NOT NULL,
    descripcion character varying(255),
    eliminado boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


ALTER TABLE public.categoria OWNER TO postgres;

--
-- Nombre: categoria_id_seq; Type: SEQUENCE; Schema: public; Usuario: postgres
--

ALTER TABLE public.categoria ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE Nombre public.categoria_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Nombre: detalle_pedido; Type: TABLE; Schema: public; Usuario: postgres
--

CREATE TABLE public.detalle_pedido (
    id bigint NOT NULL,
    cantidad integer NOT NULL,
    precio_unitario numeric(10,2) NOT NULL,
    subtotal numeric(12,2) NOT NULL,
    pedido_id bigint NOT NULL,
    producto_id bigint NOT NULL,
    eliminado boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT detalle_pedido_cantidad_check CHECK ((cantidad > 0)),
    CONSTRAINT detalle_pedido_precio_unitario_check CHECK ((precio_unitario >= (0)::numeric)),
    CONSTRAINT detalle_pedido_subtotal_check CHECK ((subtotal >= (0)::numeric))
);


ALTER TABLE public.detalle_pedido OWNER TO postgres;

--
-- Nombre: detalle_pedido_id_seq; Type: SEQUENCE; Schema: public; Usuario: postgres
--

ALTER TABLE public.detalle_pedido ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE Nombre public.detalle_pedido_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Nombre: pedido; Type: TABLE; Schema: public; Usuario: postgres
--

CREATE TABLE public.pedido (
    id bigint NOT NULL,
    fecha date DEFAULT CURRENT_DATE NOT NULL,
    estado public.estado_pedido DEFAULT 'PENDIENTE'::public.estado_pedido NOT NULL,
    total numeric(12,2) DEFAULT 0 NOT NULL,
    forma_pago public.forma_pago NOT NULL,
    usuario_id bigint NOT NULL,
    eliminado boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT chk_pedido_fecha_no_futura CHECK ((fecha <= (created_at)::date)),
    CONSTRAINT pedido_total_check CHECK ((total >= (0)::numeric))
);


ALTER TABLE public.pedido OWNER TO postgres;

--
-- Nombre: pedido_id_seq; Type: SEQUENCE; Schema: public; Usuario: postgres
--

ALTER TABLE public.pedido ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE Nombre public.pedido_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Nombre: producto; Type: TABLE; Schema: public; Usuario: postgres
--

CREATE TABLE public.producto (
    id bigint NOT NULL,
    nombre character varying(120) NOT NULL,
    precio numeric(10,2) NOT NULL,
    descripcion character varying(255),
    stock integer DEFAULT 0 NOT NULL,
    imagen character varying(255),
    disponible boolean DEFAULT true NOT NULL,
    categoria_id bigint NOT NULL,
    eliminado boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT producto_precio_check CHECK ((precio >= (0)::numeric)),
    CONSTRAINT producto_stock_check CHECK ((stock >= 0))
);


ALTER TABLE public.producto OWNER TO postgres;

--
-- Nombre: producto_id_seq; Type: SEQUENCE; Schema: public; Usuario: postgres
--

ALTER TABLE public.producto ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE Nombre public.producto_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Nombre: usuario; Type: TABLE; Schema: public; Usuario: postgres
--

CREATE TABLE public.usuario (
    id bigint NOT NULL,
    nombre character varying(80) NOT NULL,
    apellido character varying(80) NOT NULL,
    mail character varying(120) NOT NULL,
    celular character varying(30),
    contrasena character varying(255) NOT NULL,
    rol public.rol DEFAULT 'USUARIO'::public.rol NOT NULL,
    eliminado boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


ALTER TABLE public.usuario OWNER TO postgres;

--
-- Nombre: usuario_id_seq; Type: SEQUENCE; Schema: public; Usuario: postgres
--

ALTER TABLE public.usuario ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE Nombre public.usuario_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Nombre: v_categorias_vigentes; Type: VIEW; Schema: public; Usuario: postgres
--

CREATE VIEW public.v_categorias_vigentes AS
 SELECT id,
    nombre,
    descripcion
   FROM public.categoria
  WHERE (eliminado = false);


ALTER VIEW public.v_categorias_vigentes OWNER TO postgres;

--
-- Nombre: v_pedido_detalle; Type: VIEW; Schema: public; Usuario: postgres
--

CREATE VIEW public.v_pedido_detalle AS
 SELECT dp.id,
    dp.pedido_id,
    pr.id AS producto_id,
    pr.nombre AS producto,
    dp.cantidad,
    dp.precio_unitario,
    dp.subtotal
   FROM (public.detalle_pedido dp
     JOIN public.producto pr ON ((pr.id = dp.producto_id)))
  WHERE (dp.eliminado = false);


ALTER VIEW public.v_pedido_detalle OWNER TO postgres;

--
-- Nombre: v_pedidos_resumen; Type: VIEW; Schema: public; Usuario: postgres
--

CREATE VIEW public.v_pedidos_resumen AS
 SELECT ped.id,
    ped.usuario_id,
    (((u.nombre)::text || ' '::text) || (u.apellido)::text) AS usuario,
    ped.fecha,
    ped.estado,
    ped.forma_pago,
    ped.total
   FROM (public.pedido ped
     JOIN public.usuario u ON ((u.id = ped.usuario_id)))
  WHERE (ped.eliminado = false);


ALTER VIEW public.v_pedidos_resumen OWNER TO postgres;

--
-- Nombre: v_productos_vigentes; Type: VIEW; Schema: public; Usuario: postgres
--

CREATE VIEW public.v_productos_vigentes AS
 SELECT p.id,
    p.nombre,
    p.precio,
    p.stock,
    p.disponible,
    c.id AS categoria_id,
    c.nombre AS categoria
   FROM (public.producto p
     JOIN public.categoria c ON ((c.id = p.categoria_id)))
  WHERE ((p.eliminado = false) AND (c.eliminado = false));


ALTER VIEW public.v_productos_vigentes OWNER TO postgres;

--
-- Data for Nombre: categoria; Type: TABLE DATA; Schema: public; Usuario: postgres
--

COPY public.categoria (id, nombre, descripcion, eliminado, created_at) FROM stdin;
1	Pizzas	Pizzas a la piedra y al molde	f	2026-09-01 02:39:18.838059-03
2	Empanadas	Variedad de empanadas caseras	f	2026-09-01 02:39:18.838059-03
3	Bebidas	Bebidas con y sin alcohol	f	2026-09-01 02:39:18.838059-03
4	Postres	Postres y dulces	f	2026-09-01 02:39:18.838059-03
5	Descontinuada	Categoría vieja que ya no se usa	t	2026-09-01 02:39:18.84207-03
\.


--
-- Data for Nombre: detalle_pedido; Type: TABLE DATA; Schema: public; Usuario: postgres
--

COPY public.detalle_pedido (id, cantidad, precio_unitario, subtotal, pedido_id, producto_id, eliminado, created_at) FROM stdin;
1	2	3200.00	6400.00	1	1	f	2026-09-01 02:39:18.852519-03
2	3	700.00	2100.00	1	4	f	2026-09-01 02:39:18.852519-03
3	1	3500.00	3500.00	2	2	f	2026-09-01 02:39:18.858503-03
4	1	1800.00	1800.00	2	7	f	2026-09-01 02:39:18.858503-03
5	6	650.00	3900.00	3	5	f	2026-09-01 02:39:18.862233-03
6	1	1200.00	1200.00	3	9	f	2026-09-01 02:39:18.862233-03
7	3	3600.00	10800.00	4	3	f	2026-09-01 02:39:18.865076-03
8	2	1800.00	3600.00	4	7	f	2026-09-01 02:39:18.865076-03
9	1	700.00	700.00	5	4	t	2026-09-01 02:39:18.868679-03
13	1	3600.00	3600.00	8	3	f	2026-09-01 18:12:47.71121-03
14	1	3200.00	3200.00	10	1	f	2026-09-01 18:20:54.155288-03
15	1	3200.00	3200.00	11	1	f	2026-09-01 18:24:09.857352-03
\.


--
-- Data for Nombre: pedido; Type: TABLE DATA; Schema: public; Usuario: postgres
--

COPY public.pedido (id, fecha, estado, total, forma_pago, usuario_id, eliminado, created_at) FROM stdin;
1	2026-06-01	TERMINADO	8500.00	EFECTIVO	2	f	2026-09-01 02:39:18.850197-03
2	2026-06-05	CONFIRMADO	5300.00	TARJETA	3	f	2026-09-01 02:39:18.857307-03
3	2026-07-10	PENDIENTE	5100.00	TRANSFERENCIA	4	f	2026-09-01 02:39:18.861224-03
4	2026-07-15	TERMINADO	14400.00	EFECTIVO	2	f	2026-09-01 02:39:18.864143-03
5	2026-07-18	CANCELADO	700.00	EFECTIVO	3	t	2026-09-01 02:39:18.867365-03
8	2026-09-01	PENDIENTE	3600.00	EFECTIVO	3	f	2026-09-01 18:12:47.71121-03
10	2026-09-01	PENDIENTE	3200.00	EFECTIVO	1	f	2026-09-01 18:20:54.155288-03
11	2026-09-01	PENDIENTE	3200.00	EFECTIVO	1	f	2026-09-01 18:24:09.857352-03
\.


--
-- Data for Nombre: producto; Type: TABLE DATA; Schema: public; Usuario: postgres
--

COPY public.producto (id, nombre, precio, descripcion, stock, imagen, disponible, categoria_id, eliminado, created_at) FROM stdin;
2	Fugazzeta	3500.00	Pizza de cebolla	15	\N	t	1	f	2026-09-01 02:39:18.842674-03
4	Carne	700.00	Empanada de carne cortada a cuchillo	100	\N	t	2	f	2026-09-01 02:39:18.842674-03
5	Jamón y queso	650.00	Empanada de jamón y queso	80	\N	t	2	f	2026-09-01 02:39:18.842674-03
6	Humita	650.00	Empanada de humita	0	\N	f	2	f	2026-09-01 02:39:18.842674-03
7	Coca-Cola 1.5L	1800.00	Gaseosa línea Coca-Cola	40	\N	t	3	f	2026-09-01 02:39:18.842674-03
8	Agua sin gas	900.00	Botella 500ml	60	\N	t	3	f	2026-09-01 02:39:18.842674-03
9	Flan casero	1200.00	Flan con dulce de leche	20	\N	t	4	f	2026-09-01 02:39:18.842674-03
10	Promo vieja	1000.00	Producto retirado del catálogo	0	\N	f	1	t	2026-09-01 02:39:18.846525-03
3	Napolitana	3600.00	Pizza con tomate y ajo	0	\N	t	1	f	2026-09-01 02:39:18.842674-03
1	Muzzarella	3200.00	Pizza clásica de muzzarella	13	\N	t	1	f	2026-09-01 02:39:18.842674-03
\.


--
-- Data for Nombre: usuario; Type: TABLE DATA; Schema: public; Usuario: postgres
--

COPY public.usuario (id, nombre, apellido, mail, celular, contrasena, rol, eliminado, created_at) FROM stdin;
1	Ana	Garis	ana.garis@mail.com	2611111111	hash_ana	ADMIN	f	2026-09-01 02:39:18.84705-03
2	Juan	Pérez	juan.perez@mail.com	2612222222	hash_juan	USUARIO	f	2026-09-01 02:39:18.84705-03
3	María	López	maria.lopez@mail.com	2613333333	hash_maria	USUARIO	f	2026-09-01 02:39:18.84705-03
4	Carlos	Fernández	carlos.fdz@mail.com	2614444444	hash_carlos	USUARIO	f	2026-09-01 02:39:18.84705-03
5	Ex	Cliente	ex.cliente@mail.com	2615555555	hash_ex	USUARIO	t	2026-09-01 02:39:18.849649-03
\.


--
-- Nombre: categoria_id_seq; Type: SEQUENCE SET; Schema: public; Usuario: postgres
--

SELECT pg_catalog.setval('public.categoria_id_seq', 5, true);


--
-- Nombre: detalle_pedido_id_seq; Type: SEQUENCE SET; Schema: public; Usuario: postgres
--

SELECT pg_catalog.setval('public.detalle_pedido_id_seq', 15, true);


--
-- Nombre: pedido_id_seq; Type: SEQUENCE SET; Schema: public; Usuario: postgres
--

SELECT pg_catalog.setval('public.pedido_id_seq', 11, true);


--
-- Nombre: producto_id_seq; Type: SEQUENCE SET; Schema: public; Usuario: postgres
--

SELECT pg_catalog.setval('public.producto_id_seq', 10, true);


--
-- Nombre: usuario_id_seq; Type: SEQUENCE SET; Schema: public; Usuario: postgres
--

SELECT pg_catalog.setval('public.usuario_id_seq', 5, true);


--
-- Nombre: categoria categoria_nombre_key; Type: CONSTRAINT; Schema: public; Usuario: postgres
--

ALTER TABLE ONLY public.categoria
    ADD CONSTRAINT categoria_nombre_key UNIQUE (nombre);


--
-- Nombre: categoria categoria_pkey; Type: CONSTRAINT; Schema: public; Usuario: postgres
--

ALTER TABLE ONLY public.categoria
    ADD CONSTRAINT categoria_pkey PRIMARY KEY (id);


--
-- Nombre: detalle_pedido detalle_pedido_pedido_id_producto_id_key; Type: CONSTRAINT; Schema: public; Usuario: postgres
--

ALTER TABLE ONLY public.detalle_pedido
    ADD CONSTRAINT detalle_pedido_pedido_id_producto_id_key UNIQUE (pedido_id, producto_id);


--
-- Nombre: detalle_pedido detalle_pedido_pkey; Type: CONSTRAINT; Schema: public; Usuario: postgres
--

ALTER TABLE ONLY public.detalle_pedido
    ADD CONSTRAINT detalle_pedido_pkey PRIMARY KEY (id);


--
-- Nombre: pedido pedido_pkey; Type: CONSTRAINT; Schema: public; Usuario: postgres
--

ALTER TABLE ONLY public.pedido
    ADD CONSTRAINT pedido_pkey PRIMARY KEY (id);


--
-- Nombre: producto producto_pkey; Type: CONSTRAINT; Schema: public; Usuario: postgres
--

ALTER TABLE ONLY public.producto
    ADD CONSTRAINT producto_pkey PRIMARY KEY (id);


--
-- Nombre: usuario usuario_mail_key; Type: CONSTRAINT; Schema: public; Usuario: postgres
--

ALTER TABLE ONLY public.usuario
    ADD CONSTRAINT usuario_mail_key UNIQUE (mail);


--
-- Nombre: usuario usuario_pkey; Type: CONSTRAINT; Schema: public; Usuario: postgres
--

ALTER TABLE ONLY public.usuario
    ADD CONSTRAINT usuario_pkey PRIMARY KEY (id);


--
-- Nombre: ix_categoria_nombre_vigente; Type: INDEX; Schema: public; Usuario: postgres
--

CREATE INDEX ix_categoria_nombre_vigente ON public.categoria USING btree (nombre) WHERE (eliminado = false);


--
-- Nombre: ix_detalle_producto_id; Type: INDEX; Schema: public; Usuario: postgres
--

CREATE INDEX ix_detalle_producto_id ON public.detalle_pedido USING btree (producto_id);


--
-- Nombre: ix_pedido_usuario_id; Type: INDEX; Schema: public; Usuario: postgres
--

CREATE INDEX ix_pedido_usuario_id ON public.pedido USING btree (usuario_id);


--
-- Nombre: ix_producto_categoria_id; Type: INDEX; Schema: public; Usuario: postgres
--

CREATE INDEX ix_producto_categoria_id ON public.producto USING btree (categoria_id);


--
-- Nombre: ix_producto_nombre_vigente; Type: INDEX; Schema: public; Usuario: postgres
--

CREATE INDEX ix_producto_nombre_vigente ON public.producto USING btree (nombre) WHERE (eliminado = false);


--
-- Nombre: ix_usuario_mail_vigente; Type: INDEX; Schema: public; Usuario: postgres
--

CREATE INDEX ix_usuario_mail_vigente ON public.usuario USING btree (mail) WHERE (eliminado = false);


--
-- Nombre: detalle_pedido trg_subtotal; Type: TRIGGER; Schema: public; Usuario: postgres
--

CREATE TRIGGER trg_subtotal BEFORE INSERT OR UPDATE ON public.detalle_pedido FOR EACH ROW EXECUTE FUNCTION public.fn_set_subtotal();


--
-- Nombre: detalle_pedido trg_total_ins; Type: TRIGGER; Schema: public; Usuario: postgres
--

CREATE TRIGGER trg_total_ins AFTER INSERT ON public.detalle_pedido REFERENCING NEW TABLE AS afectados FOR EACH STATEMENT EXECUTE FUNCTION public.fn_recalcular_total();


--
-- Nombre: detalle_pedido trg_total_upd; Type: TRIGGER; Schema: public; Usuario: postgres
--

CREATE TRIGGER trg_total_upd AFTER UPDATE ON public.detalle_pedido REFERENCING NEW TABLE AS afectados FOR EACH STATEMENT EXECUTE FUNCTION public.fn_recalcular_total();


--
-- Nombre: detalle_pedido trg_validar_stock_detalle; Type: TRIGGER; Schema: public; Usuario: postgres
--

CREATE TRIGGER trg_validar_stock_detalle BEFORE INSERT OR UPDATE OF cantidad ON public.detalle_pedido FOR EACH ROW EXECUTE FUNCTION public.fn_validar_stock_detalle();


--
-- Nombre: pedido trg_validar_transicion_estado; Type: TRIGGER; Schema: public; Usuario: postgres
--

CREATE TRIGGER trg_validar_transicion_estado BEFORE UPDATE OF estado ON public.pedido FOR EACH ROW EXECUTE FUNCTION public.fn_validar_transicion_estado();


--
-- Nombre: detalle_pedido detalle_pedido_pedido_id_fkey; Type: FK CONSTRAINT; Schema: public; Usuario: postgres
--

ALTER TABLE ONLY public.detalle_pedido
    ADD CONSTRAINT detalle_pedido_pedido_id_fkey FOREIGN KEY (pedido_id) REFERENCES public.pedido(id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Nombre: detalle_pedido detalle_pedido_producto_id_fkey; Type: FK CONSTRAINT; Schema: public; Usuario: postgres
--

ALTER TABLE ONLY public.detalle_pedido
    ADD CONSTRAINT detalle_pedido_producto_id_fkey FOREIGN KEY (producto_id) REFERENCES public.producto(id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Nombre: pedido pedido_usuario_id_fkey; Type: FK CONSTRAINT; Schema: public; Usuario: postgres
--

ALTER TABLE ONLY public.pedido
    ADD CONSTRAINT pedido_usuario_id_fkey FOREIGN KEY (usuario_id) REFERENCES public.usuario(id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Nombre: producto producto_categoria_id_fkey; Type: FK CONSTRAINT; Schema: public; Usuario: postgres
--

ALTER TABLE ONLY public.producto
    ADD CONSTRAINT producto_categoria_id_fkey FOREIGN KEY (categoria_id) REFERENCES public.categoria(id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- PostgreSQL database dump complete
--

\unrestrict wKzEkNjdUb7n1v55Oyzv2zbvPUJAnDwQQVsH0eXUtngfpedGIIsMLwUjUrVieGw

