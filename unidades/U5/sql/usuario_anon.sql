-- =====================================================================
-- TP U5 Parte D — usuario_anon.sql (Food Store, Escudero/Naranjo)
-- Seudonimizacion determinista: id sintetico, sin nombre/apellido/mail/
-- celular/contrasena reales. Preserva rol + mes de alta.
-- =====================================================================
DROP TABLE IF EXISTS usuario_anon;

CREATE TABLE usuario_anon (
  id         BIGINT PRIMARY KEY,
  nombre     VARCHAR(80)  NOT NULL,
  apellido   VARCHAR(80)  NOT NULL,
  mail       VARCHAR(120) NOT NULL UNIQUE,
  celular    VARCHAR(30),
  contrasena VARCHAR(255) NOT NULL,
  rol        rol          NOT NULL,
  eliminado  BOOLEAN      NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ  NOT NULL
);

-- id_anon es un surrogate estable para esta foto de la tabla: no conserva
-- el id real. El hash tambien se deriva del surrogate, no del mail real.
WITH base AS (
  SELECT id, rol, eliminado, created_at,
         row_number() OVER (ORDER BY id) AS id_anon
  FROM usuario
)
INSERT INTO usuario_anon (id, nombre, apellido, mail, celular, contrasena, rol, eliminado, created_at)
SELECT
  b.id_anon,
  'Anon' AS nombre,
  ('Usuario ' || b.id_anon) AS apellido,
  ('usuario.anon' || b.id_anon || '@example.invalid') AS mail,
  ('2600000' || lpad(b.id_anon::text, 3, '0')) AS celular,
  md5(b.id_anon::text || '|sal_u5') AS contrasena,
  b.rol,
  b.eliminado,
  date_trunc('month', b.created_at) AS created_at
FROM base b
ON CONFLICT (id) DO UPDATE SET
  nombre=EXCLUDED.nombre, apellido=EXCLUDED.apellido, mail=EXCLUDED.mail,
  celular=EXCLUDED.celular, contrasena=EXCLUDED.contrasena,
  rol=EXCLUDED.rol, eliminado=EXCLUDED.eliminado, created_at=EXCLUDED.created_at;

-- La tabla anonima es un artefacto de la Parte D: no se expone a los roles
-- de aplicacion ni a admin_datos. Solo el owner (postgres) la consulta para
-- la verificacion de equivalencia. Esto hace determinista la evidencia aunque
-- los default privileges otorguen SELECT/DML a tablas futuras.
REVOKE ALL ON usuario_anon FROM PUBLIC,
  rol_app_lectura, rol_app_escritura, rol_soporte, rol_reportes, rol_auditor,
  app_web, auditor_ext, admin_datos;

-- Las consultas Q_real/Q_anon y su doble EXCEPT viven en
-- sql/verificacion_equivalencia.sql.
