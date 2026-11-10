-- =====================================================================
-- U4 · Plan de reversión de la migración FNBC
-- Food Store — Escudero / Naranjo — PostgreSQL 16+
--
-- Revierte 01_migrar_fnbc_transaccional.sql:
--   1. Elimina la vista y las tablas descompuestas.
--   2. Restaura el nombre original de la tabla legada.
--   3. Verifica que la tabla restaurada coincide con la instantánea.
--
-- Es idempotente: si la migración no está aplicada, falla con un mensaje
-- claro en lugar de dejar la base a medias.
-- =====================================================================
\set ON_ERROR_STOP on

BEGIN;

DO $$
BEGIN
  IF to_regclass('public.control_lote_almacen_legado') IS NULL THEN
    RAISE EXCEPTION 'No hay migración aplicada: falta control_lote_almacen_legado.';
  END IF;
  IF to_regclass('public.control_lote_almacen_respaldo') IS NULL THEN
    RAISE EXCEPTION 'No existe la instantánea control_lote_almacen_respaldo: rollback no verificable.';
  END IF;
END $$;

DROP VIEW IF EXISTS v_control_lote_almacen;
DROP TABLE IF EXISTS lote_responsable;
DROP TABLE IF EXISTS responsable_deposito;

ALTER TABLE control_lote_almacen_legado RENAME TO control_lote_almacen;

DO $$
DECLARE
  v_actual  BIGINT;
  v_resp    BIGINT;
  v_diff    BIGINT;
BEGIN
  SELECT count(*) INTO v_actual FROM control_lote_almacen;
  SELECT count(*) INTO v_resp   FROM control_lote_almacen_respaldo;

  SELECT count(*) INTO v_diff FROM (
    SELECT lote_id, deposito_id, responsable_control_id FROM control_lote_almacen
    EXCEPT
    SELECT lote_id, deposito_id, responsable_control_id FROM control_lote_almacen_respaldo
  ) s;

  IF v_actual <> v_resp OR v_diff <> 0 THEN
    RAISE EXCEPTION
      'Rollback inconsistente: actual=% respaldo=% diferencias=%',
      v_actual, v_resp, v_diff;
  END IF;

  RAISE NOTICE 'Rollback verificado: % filas restauradas, diferencias = 0', v_actual;
END $$;

COMMIT;

SELECT count(*) AS filas_restauradas FROM control_lote_almacen;
SELECT * FROM control_lote_almacen ORDER BY lote_id;
