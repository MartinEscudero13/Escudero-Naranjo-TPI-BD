-- =====================================================================
-- U4 · Migración a FNBC dentro de una transacción reversible
-- Food Store — Escudero / Naranjo — PostgreSQL 16+
--
-- Precondición: 00_preparar_legado.sql ejecutado en una base de prueba.
-- Este script:
--   1. Toma una instantánea del legado (control_lote_almacen_respaldo).
--   2. Retira el legado (lo renombra, no lo borra).
--   3. Crea R1(ResponsableControlID, DepositoID) y
--           R2(LoteID, ResponsableControlID) en FNBC.
--   4. Crea la vista de compatibilidad v_control_lote_almacen.
--   5. Migra y verifica sin pérdida con doble EXCEPT.
--   6. Confirma SOLO si todas las verificaciones pasan.
--
-- Plan de reversión: 02_rollback_fnbc.sql
-- =====================================================================
\set ON_ERROR_STOP on

BEGIN;

-- ---------------------------------------------------------------------
-- 0. Precondiciones
-- ---------------------------------------------------------------------
DO $$
BEGIN
  IF to_regclass('public.control_lote_almacen') IS NULL THEN
    RAISE EXCEPTION 'Falta control_lote_almacen. Ejecutar 00_preparar_legado.sql primero.';
  END IF;
  IF to_regclass('public.control_lote_almacen_legado') IS NOT NULL THEN
    RAISE EXCEPTION 'Ya existe control_lote_almacen_legado: la migración ya se aplicó. Usar 02_rollback_fnbc.sql para volver atrás.';
  END IF;
END $$;

-- ---------------------------------------------------------------------
-- 1. Instantánea inmutable del legado (soporte del rollback)
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS control_lote_almacen_respaldo;
CREATE TABLE control_lote_almacen_respaldo AS
SELECT * FROM control_lote_almacen;

-- ---------------------------------------------------------------------
-- 2. Retirar el legado sin destruirlo
-- ---------------------------------------------------------------------
ALTER TABLE control_lote_almacen RENAME TO control_lote_almacen_legado;

-- ---------------------------------------------------------------------
-- 3. Descomposición en FNBC
--    R1(responsable_control_id, deposito_id)  PK responsable
--    R2(lote_id, responsable_control_id)      PK (lote, responsable)
-- ---------------------------------------------------------------------
DROP VIEW IF EXISTS v_control_lote_almacen;
DROP TABLE IF EXISTS lote_responsable;
DROP TABLE IF EXISTS responsable_deposito;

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
-- 4. Vista de compatibilidad (reunión natural por responsable)
-- ---------------------------------------------------------------------
CREATE VIEW v_control_lote_almacen AS
SELECT r2.lote_id,
       r1.deposito_id,
       r2.responsable_control_id
FROM   lote_responsable r2
JOIN   responsable_deposito r1 USING (responsable_control_id);

-- ---------------------------------------------------------------------
-- 5. Migración de datos
-- ---------------------------------------------------------------------
INSERT INTO responsable_deposito (responsable_control_id, deposito_id)
SELECT DISTINCT responsable_control_id, deposito_id
FROM   control_lote_almacen_legado;

INSERT INTO lote_responsable (lote_id, responsable_control_id)
SELECT lote_id, responsable_control_id
FROM   control_lote_almacen_legado;

-- ---------------------------------------------------------------------
-- 6. Verificación de migración sin pérdida
--    - Mismos conteos
--    - Doble EXCEPT vacío en ambos sentidos
--    - Ningún responsable con dos depósitos (DF2 preservada)
-- ---------------------------------------------------------------------
DO $$
DECLARE
  v_legado      BIGINT;
  v_vista       BIGINT;
  v_solo_vista  BIGINT;
  v_solo_legado BIGINT;
  v_conflictos  BIGINT;
BEGIN
  SELECT count(*) INTO v_legado      FROM control_lote_almacen_legado;
  SELECT count(*) INTO v_vista       FROM v_control_lote_almacen;

  SELECT count(*) INTO v_solo_vista FROM (
    SELECT lote_id, deposito_id, responsable_control_id FROM v_control_lote_almacen
    EXCEPT
    SELECT lote_id, deposito_id, responsable_control_id FROM control_lote_almacen_legado
  ) s;

  SELECT count(*) INTO v_solo_legado FROM (
    SELECT lote_id, deposito_id, responsable_control_id FROM control_lote_almacen_legado
    EXCEPT
    SELECT lote_id, deposito_id, responsable_control_id FROM v_control_lote_almacen
  ) s;

  SELECT count(*) INTO v_conflictos FROM (
    SELECT responsable_control_id
    FROM   responsable_deposito
    GROUP BY responsable_control_id
    HAVING count(DISTINCT deposito_id) > 1
  ) c;

  IF v_legado <> v_vista OR v_solo_vista <> 0 OR v_solo_legado <> 0 THEN
    RAISE EXCEPTION
      'Migración con pérdida: legado=% vista=% solo_vista=% solo_legado=%',
      v_legado, v_vista, v_solo_vista, v_solo_legado;
  END IF;

  IF v_conflictos <> 0 THEN
    RAISE EXCEPTION 'DF2 violada: % responsables con más de un depósito', v_conflictos;
  END IF;

  RAISE NOTICE 'Migración FNBC verificada: % filas, doble EXCEPT = 0, DF2 OK', v_legado;
END $$;

COMMIT;

-- Evidencia posterior al COMMIT
SELECT 'legado' AS origen, count(*) AS filas FROM control_lote_almacen_legado
UNION ALL
SELECT 'vista', count(*) FROM v_control_lote_almacen
UNION ALL
SELECT 'r1_responsable_deposito', count(*) FROM responsable_deposito
UNION ALL
SELECT 'r2_lote_responsable', count(*) FROM lote_responsable
ORDER BY origen;
