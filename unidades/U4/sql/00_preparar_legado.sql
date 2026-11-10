-- =====================================================================
-- U4 · Preparación del esquema heredado (ControlLoteAlmacen)
-- Food Store — Escudero / Naranjo — PostgreSQL 16+
--
-- Este script SOLO crea el escenario legado con redundancias. No migra.
-- Se ejecuta sobre una base de prueba (foodstore_u4), nunca sobre foodstore.
--
-- Orden:
--   1) 00_preparar_legado.sql
--   2) 01_migrar_fnbc_transaccional.sql
--   3) 02_rollback_fnbc.sql        (opcional, para demostrar reversibilidad)
-- =====================================================================
\set ON_ERROR_STOP on

BEGIN;

-- ---------------------------------------------------------------------
-- 1. Tablas maestras mínimas
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS control_lote_almacen CASCADE;
DROP TABLE IF EXISTS lote CASCADE;
DROP TABLE IF EXISTS deposito CASCADE;

CREATE TABLE lote (
  id          BIGINT PRIMARY KEY,
  descripcion VARCHAR(120) NOT NULL DEFAULT 'Lote mayorista'
);

CREATE TABLE deposito (
  id     BIGINT PRIMARY KEY,
  nombre VARCHAR(120) NOT NULL DEFAULT 'Deposito'
);

INSERT INTO lote (id, descripcion) VALUES
  (501, 'Lote 501'),
  (502, 'Lote 502'),
  (503, 'Lote 503');

INSERT INTO deposito (id, nombre) VALUES
  (30, 'Deposito 30'),
  (31, 'Deposito 31');

-- Responsables de control (dotación de usuarios del proyecto).
INSERT INTO usuario (id, nombre, apellido, mail, celular, contrasena, rol)
OVERRIDING SYSTEM VALUE
VALUES
  (801, 'Resp', 'Control 801', 'responsable.801@mail.com', '2610000801', 'hash_801', 'USUARIO'),
  (802, 'Resp', 'Control 802', 'responsable.802@mail.com', '2610000802', 'hash_802', 'USUARIO')
ON CONFLICT (id) DO NOTHING;

-- ---------------------------------------------------------------------
-- 2. Esquema heredado con redundancia
--    R(LoteID, DepositoID, ResponsableControlID)
--    PK (LoteID, DepositoID)
--    DF1: {LoteID, DepositoID} -> ResponsableControlID
--    DF2: ResponsableControlID -> DepositoID   (viola FNBC)
-- ---------------------------------------------------------------------
CREATE TABLE control_lote_almacen (
  lote_id                BIGINT NOT NULL REFERENCES lote(id)
    ON DELETE RESTRICT ON UPDATE CASCADE,
  deposito_id            BIGINT NOT NULL REFERENCES deposito(id)
    ON DELETE RESTRICT ON UPDATE CASCADE,
  responsable_control_id BIGINT NOT NULL REFERENCES usuario(id)
    ON DELETE RESTRICT ON UPDATE CASCADE,
  PRIMARY KEY (lote_id, deposito_id)
);

INSERT INTO control_lote_almacen VALUES
  (501, 30, 801),
  (502, 30, 801),
  (503, 31, 802);

COMMIT;

-- Verificación de la instancia legada
SELECT count(*) AS filas_legado FROM control_lote_almacen;
SELECT * FROM control_lote_almacen ORDER BY lote_id;
