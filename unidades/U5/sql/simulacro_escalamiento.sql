-- =====================================================================
-- TP U5 Parte C — paso 4: intento de escalamiento (debe FALLAR)
-- Ejecutar como app_web: como postgres el GRANT tendria exito y el simulacro no probaria nada.
-- Error esperado: permission denied / solo roles con ADMIN pueden otorgar.
-- =====================================================================
DO $$ BEGIN
  IF current_user <> 'app_web' THEN
    RAISE EXCEPTION 'Ejecutar como app_web (current_user=%). No usar postgres: el GRANT tendria exito.', current_user;
  END IF;
END $$;

GRANT admin_datos TO app_web;
