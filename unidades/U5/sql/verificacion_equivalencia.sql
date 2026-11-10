-- =====================================================================
-- TP U5 Parte D — verificacion_equivalencia.sql (Food Store, Escudero/Naranjo)
-- Genera la salida cruda de Q_real, Q_anon y los dos EXCEPT.
-- =====================================================================

\qecho === Q_REAL (usuario) ===
SELECT rol, date_trunc('month', created_at)::date AS mes_alta, count(*) AS n
FROM usuario
GROUP BY 1,2
ORDER BY 1,2;

\qecho
\qecho === Q_ANON (usuario_anon) ===
SELECT rol, date_trunc('month', created_at)::date AS mes_alta, count(*) AS n
FROM usuario_anon
GROUP BY 1,2
ORDER BY 1,2;

\qecho
\qecho === EXCEPT Q_REAL - Q_ANON (debe dar 0 filas) ===
SELECT rol, date_trunc('month', created_at)::date AS mes_alta, count(*) AS n
FROM usuario
GROUP BY 1,2
EXCEPT
SELECT rol, date_trunc('month', created_at)::date AS mes_alta, count(*) AS n
FROM usuario_anon
GROUP BY 1,2;

\qecho
\qecho === EXCEPT Q_ANON - Q_REAL (debe dar 0 filas) ===
SELECT rol, date_trunc('month', created_at)::date AS mes_alta, count(*) AS n
FROM usuario_anon
GROUP BY 1,2
EXCEPT
SELECT rol, date_trunc('month', created_at)::date AS mes_alta, count(*) AS n
FROM usuario
GROUP BY 1,2;

\qecho
\qecho === MUESTRA usuario_anon (5 filas; sin datos reales) ===
SELECT id, nombre, apellido, mail, celular, rol, eliminado, created_at
FROM usuario_anon
ORDER BY id;

\qecho
\qecho === CONTEO usuario / usuario_anon ===
SELECT 'usuario' AS tabla, count(*) AS filas FROM usuario
UNION ALL
SELECT 'usuario_anon', count(*) FROM usuario_anon;
