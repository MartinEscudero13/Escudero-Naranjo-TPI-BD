# Protocolo de seguridad — Food Store

## 1. Copia
Nunca se trabaja sobre la base real. Se crea una copia de trabajo:

    createdb -T foodstore copia_trabajo

Si `foodstore` no existe como plantilla todavía, se arma la copia desde cero:

    createdb copia_trabajo
    psql -d copia_trabajo -f ../sql/schema.sql
    psql -d copia_trabajo -f ../sql/data.sql
    psql -d copia_trabajo -f ../sql/objects.sql

## 2. Transacción
Todo script que escribe corre primero así, contra `copia_trabajo`:

    BEGIN;
    -- (comando generado por la IA o propio)
    ROLLBACK;   -- se pasa a COMMIT solo después de revisar filas afectadas / mensajes

## 3. Respaldo
Antes de cualquier ALTER, DROP o migración sobre `copia_trabajo`:

    pg_dump copia_trabajo > respaldo_$(date +%Y%m%d_%H%M).sql