-- =====================================================================
-- TP U5 Parte C — simulacro_incidente.sql (Food Store, Escudero/Naranjo)
-- Secuencia controlada SOLO contra foodstore_u5 (entorno propio).
-- 1) 3 logins fallidos contra fn_autenticar
-- 2) 1 login exitoso
-- 3) lectura masiva de usuario (columnas permitidas)
--
-- EJECUTAR COMO app_web, para que el log muestre la
-- identidad real del rol comprometido.
-- El paso 4 (GRANT admin_datos TO app_web) esta en
-- sql/simulacro_escalamiento.sql y debe fallar. El wrapper
-- sql/simulacro_incidente.ps1 ejecuta ambos y verifica el bloqueo.
-- =====================================================================

DO $$ BEGIN
  IF current_user <> 'app_web' THEN
    RAISE EXCEPTION 'Ejecutar como app_web (current_user=%). No usar postgres: el GRANT del paso 4 tendria exito.', current_user;
  END IF;
END $$;

-- 1. Intentos fallidos (atacante prueba claves)
SELECT fn_autenticar('ana.garis@mail.com', 'clave_mala_1') AS intento1;
SELECT fn_autenticar('ana.garis@mail.com', 'clave_mala_2') AS intento2;
SELECT fn_autenticar('ana.garis@mail.com', 'clave_mala_3') AS intento3;

-- 2. Inicio exitoso (acierta la clave real del seed)
SELECT fn_autenticar('ana.garis@mail.com', 'hash_ana') AS login_ok;

-- 3. Lectura masiva de usuario (exfiltracion simulada, solo columnas permitidas)
SELECT id, nombre, apellido, mail, rol FROM usuario ORDER BY id;
