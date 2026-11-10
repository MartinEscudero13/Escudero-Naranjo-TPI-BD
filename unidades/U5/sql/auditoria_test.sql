-- =====================================================================
-- TP U5 Parte B — auditoria_test.sql (Food Store, Escudero/Naranjo)
-- =====================================================================
-- Nota: con log_statement='mod' los SELECT no se registran; el login
-- fallido se provoca desde shell con una password incorrecta.

-- 1. Lectura
SELECT count(*) AS productos_vigentes FROM producto WHERE eliminado = FALSE;

-- 2. Insercion
INSERT INTO categoria (nombre, descripcion)
VALUES ('AuditoriaTest', 'categoria de prueba U5')
ON CONFLICT (nombre) DO NOTHING;

-- 3. Actualizacion
UPDATE categoria SET descripcion = 'modificada auditoria U5'
WHERE nombre = 'AuditoriaTest';

-- 4. Control funcional de fn_autenticar
SELECT fn_autenticar('no.existe@mail.com', 'hash_malo') AS login_fallido;
