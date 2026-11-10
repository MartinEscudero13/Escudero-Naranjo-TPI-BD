-- =====================================================================
-- Martin Escudero y Lautaro Naranjo
-- Food Store — schema.sql
-- Modelo físico (DDL) 
-- Tipos, tablas, restricciones de integridad e índices.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Importante
-- 0. Limpieza previa (permite reejecutar el script en una base vacía
--    o para resetear el esquema durante el desarrollo) 
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS detalle_pedido CASCADE;
DROP TABLE IF EXISTS pedido         CASCADE;
DROP TABLE IF EXISTS usuario        CASCADE;
DROP TABLE IF EXISTS producto       CASCADE;
DROP TABLE IF EXISTS categoria      CASCADE;

DROP TYPE IF EXISTS rol;
DROP TYPE IF EXISTS estado_pedido;
DROP TYPE IF EXISTS forma_pago;

-- ---------------------------------------------------------------------
-- 1. Tipos enumerados
-- ---------------------------------------------------------------------
CREATE TYPE rol           AS ENUM ('ADMIN', 'USUARIO');
CREATE TYPE estado_pedido AS ENUM ('PENDIENTE', 'CONFIRMADO',
                                   'TERMINADO', 'CANCELADO');
CREATE TYPE forma_pago    AS ENUM ('TARJETA', 'TRANSFERENCIA', 'EFECTIVO');

-- ---------------------------------------------------------------------
-- 2. Tablas
-- ---------------------------------------------------------------------

-- categoria ------------------------------------------------------------
CREATE TABLE categoria (
    id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    -- NOTA: el fragmento de referencia del enunciado traía "BIGGINT"
    -- (error tipográfico deliberado). Se corrige aquí a BIGINT.
    nombre      VARCHAR(80)  NOT NULL UNIQUE,
    descripcion VARCHAR(255),
    eliminado   BOOLEAN      NOT NULL DEFAULT FALSE,
    created_at  TIMESTAMPTZ  NOT NULL DEFAULT now()
);

-- producto ---------------------------------------------------------------
CREATE TABLE producto (
    id           BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nombre       VARCHAR(120)  NOT NULL,
    precio       NUMERIC(10,2) NOT NULL CHECK (precio >= 0),
    descripcion  VARCHAR(255),
    stock        INTEGER       NOT NULL DEFAULT 0 CHECK (stock >= 0),
    imagen       VARCHAR(255),
    disponible   BOOLEAN       NOT NULL DEFAULT TRUE,
    categoria_id BIGINT        NOT NULL REFERENCES categoria(id)
                                ON DELETE RESTRICT ON UPDATE CASCADE,
    eliminado    BOOLEAN       NOT NULL DEFAULT FALSE,
    created_at   TIMESTAMPTZ   NOT NULL DEFAULT now()
);

-- usuario ------------------------------------------------------------
CREATE TABLE usuario (
    id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nombre      VARCHAR(80)  NOT NULL,
    apellido    VARCHAR(80)  NOT NULL,
    mail        VARCHAR(120) NOT NULL UNIQUE,
    celular     VARCHAR(30),
    contrasena  VARCHAR(255) NOT NULL,
    rol         rol          NOT NULL DEFAULT 'USUARIO',
    eliminado   BOOLEAN      NOT NULL DEFAULT FALSE,
    created_at  TIMESTAMPTZ  NOT NULL DEFAULT now()
);

-- pedido ---------------------------------------------------------------
CREATE TABLE pedido (
    id         BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    fecha      DATE          NOT NULL DEFAULT CURRENT_DATE,
    estado     estado_pedido NOT NULL DEFAULT 'PENDIENTE',
    total      NUMERIC(12,2) NOT NULL DEFAULT 0 CHECK (total >= 0),
    forma_pago forma_pago    NOT NULL,
    usuario_id BIGINT        NOT NULL REFERENCES usuario(id)
                              ON DELETE RESTRICT ON UPDATE CASCADE,
    eliminado  BOOLEAN       NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ   NOT NULL DEFAULT now()
);

-- detalle_pedido ---------------------------------------------------------
CREATE TABLE detalle_pedido (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    cantidad        INTEGER       NOT NULL CHECK (cantidad > 0),
    precio_unitario NUMERIC(10,2) NOT NULL CHECK (precio_unitario >= 0),
    subtotal        NUMERIC(12,2) NOT NULL CHECK (subtotal >= 0),
    pedido_id       BIGINT        NOT NULL REFERENCES pedido(id)
                                   ON DELETE RESTRICT ON UPDATE CASCADE,
    producto_id     BIGINT        NOT NULL REFERENCES producto(id)
                                   ON DELETE RESTRICT ON UPDATE CASCADE,
    eliminado       BOOLEAN       NOT NULL DEFAULT FALSE,
    created_at      TIMESTAMPTZ   NOT NULL DEFAULT now(),
    UNIQUE (pedido_id, producto_id)
);

-- ---------------------------------------------------------------------
-- 3. Índices
-- ---------------------------------------------------------------------

-- Soporta el listado de productos por categoría 
CREATE INDEX ix_producto_categoria_id ON producto(categoria_id);

-- Soporta el historial de pedidos por usuario
CREATE INDEX ix_pedido_usuario_id ON pedido(usuario_id);

-- Soporta los JOIN de detalle_pedido hacia producto 
CREATE INDEX ix_detalle_producto_id ON detalle_pedido(producto_id);

-- Índices parciales: solo indexan filas vigentes (no eliminadas), que son
-- las que se consultan en el 99% de los casos. Más chicos y más rápidos
-- que un índice completo porque ignoran las filas dadas de baja. -!!-
CREATE INDEX ix_producto_nombre_vigente
    ON producto(nombre) WHERE eliminado = FALSE;

CREATE INDEX ix_categoria_nombre_vigente
    ON categoria(nombre) WHERE eliminado = FALSE;

CREATE INDEX ix_usuario_mail_vigente
    ON usuario(mail) WHERE eliminado = FALSE;


