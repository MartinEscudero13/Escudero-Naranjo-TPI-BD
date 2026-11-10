-- =====================================================================
-- TP Unidad 4 — Parte 1: FNBC sobre ControlLoteAlmacen (Food Store)
-- Escudero / Naranjo — Base de Datos II
-- Contiene: esquema original + instancia del enunciado + tablas
-- descompuestas en FNBC + vista de compatibilidad + migracion de datos
-- con verificacion de equivalencia.
-- Orden: ejecutar de corrido con psql contra copia de trabajo.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 0. Limpieza previa (permite reejecutar)
-- ---------------------------------------------------------------------
DROP VIEW IF EXISTS v_control_lote_almacen CASCADE;
DROP TABLE IF EXISTS lote_responsable CASCADE;
DROP TABLE IF EXISTS responsable_deposito CASCADE;
DROP TABLE IF EXISTS control_lote_almacen CASCADE;
DROP TABLE IF EXISTS lote CASCADE;
DROP TABLE IF EXISTS deposito CASCADE;

-- ---------------------------------------------------------------------
-- 1. Tablas maestras minimas (ids usados por la instancia).
-- ---------------------------------------------------------------------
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
  (503, 'Lote 503')
ON CONFLICT (id) DO NOTHING;

INSERT INTO deposito (id, nombre) VALUES
  (30, 'Deposito 30'),
  (31, 'Deposito 31')
ON CONFLICT (id) DO NOTHING;

-- Responsables 801/802 (dotacion de usuarios).
INSERT INTO usuario (id, nombre, apellido, mail, celular, contrasena, rol)
OVERRIDING SYSTEM VALUE
VALUES
  (801, 'Resp', 'Control 801', 'responsable.801@mail.com', '2610000801', 'hash_801', 'USUARIO'),
  (802, 'Resp', 'Control 802', 'responsable.802@mail.com', '2610000802', 'hash_802', 'USUARIO')
ON CONFLICT (id) DO NOTHING;

-- ---------------------------------------------------------------------
-- 2. Esquema original e instancia de ejemplo.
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

-- ---------------------------------------------------------------------
-- 3. Tablas descompuestas en FNBC: R1(responsable, deposito)
-- y R2(lote, responsable).
-- ---------------------------------------------------------------------
CREATE TABLE responsable_deposito (
  responsable_control_id BIGINT PRIMARY KEY REFERENCES usuario(id)
    ON DELETE RESTRICT ON UPDATE CASCADE,
  deposito_id            BIGINT NOT NULL REFERENCES deposito(id)
    ON DELETE RESTRICT ON UPDATE CASCADE
);

CREATE TABLE lote_responsable (
  lote_id                BIGINT NOT NULL REFERENCES lote(id)
    ON DELETE RESTRICT ON UPDATE CASCADE,
  responsable_control_id BIGINT NOT NULL
    REFERENCES responsable_deposito(responsable_control_id)
    ON DELETE RESTRICT ON UPDATE CASCADE,
  PRIMARY KEY (lote_id, responsable_control_id)
);

-- ---------------------------------------------------------------------
-- 4. Vista de compatibilidad (reunion natural).
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_control_lote_almacen AS
SELECT r2.lote_id,
       r1.deposito_id,
       r2.responsable_control_id
FROM   lote_responsable r2
JOIN   responsable_deposito r1 USING (responsable_control_id);

-- ---------------------------------------------------------------------
-- 5. Migracion hacia las tablas descompuestas.
-- ---------------------------------------------------------------------
INSERT INTO responsable_deposito (responsable_control_id, deposito_id)
SELECT DISTINCT responsable_control_id, deposito_id
FROM   control_lote_almacen
ON CONFLICT (responsable_control_id) DO NOTHING;

INSERT INTO lote_responsable (lote_id, responsable_control_id)
SELECT lote_id, responsable_control_id
FROM   control_lote_almacen
ON CONFLICT DO NOTHING;

-- ---------------------------------------------------------------------
-- 6. Verificacion: 0 y 0 si la reunion es sin perdida.
-- ---------------------------------------------------------------------
SELECT count(*) AS originales FROM control_lote_almacen;
SELECT count(*) AS r1 FROM responsable_deposito;
SELECT count(*) AS r2 FROM lote_responsable;
SELECT count(*) AS reconstruidas FROM v_control_lote_almacen;
SELECT count(*) AS solo_en_vista FROM (
  SELECT lote_id, deposito_id, responsable_control_id FROM v_control_lote_almacen
  EXCEPT
  SELECT lote_id, deposito_id, responsable_control_id FROM control_lote_almacen
) s;
SELECT count(*) AS solo_en_original FROM (
  SELECT lote_id, deposito_id, responsable_control_id FROM control_lote_almacen
  EXCEPT
  SELECT lote_id, deposito_id, responsable_control_id FROM v_control_lote_almacen
) s;
