-- =====================================================================
-- Food Store — TP8 · Code review (Unidad 3)
-- Hallazgo 3: ix_usuario_mail_vigente es redundante.
--
-- usuario.mail ya tiene un UNIQUE global (usuario_mail_key), que cubre la
-- misma búsqueda. Con el índice parcial el planner lo elige; al quitarlo
-- usa usuario_mail_key con el mismo costo y un tiempo igual o mejor
-- (0.134 ms vs 0.080 ms en la prueba). El parcial no aporta selectividad:
-- el filtro eliminado = FALSE se aplica sobre una única fila. Mantenerlo
-- solo agrega costo de escritura.
--
-- Este script se usa SOLO en la copia de revisión. La restauración está
-- al final para dejar la base como estaba.
-- =====================================================================

-- 1. Plan antes (con el índice parcial).
EXPLAIN (ANALYZE, BUFFERS)
SELECT id, nombre, apellido
FROM   usuario
WHERE  mail = 'juan.perez@mail.com'
  AND  eliminado = FALSE;

-- 2. Baja del índice redundante.
DROP INDEX IF EXISTS ix_usuario_mail_vigente;

-- 3. Mismo plan después: el UNIQUE sigue haciendo el trabajo.
EXPLAIN (ANALYZE, BUFFERS)
SELECT id, nombre, apellido
FROM   usuario
WHERE  mail = 'juan.perez@mail.com'
  AND  eliminado = FALSE;

-- 4. Restauración para no alterar la copia.
CREATE INDEX IF NOT EXISTS ix_usuario_mail_vigente
    ON usuario(mail) WHERE eliminado = FALSE;
