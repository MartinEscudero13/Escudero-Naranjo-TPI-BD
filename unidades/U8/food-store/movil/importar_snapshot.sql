-- =====================================================================
-- Food Store — TP8 · Unidad 8
-- Importación de la instantánea del servidor (consigna 2.a)
--
-- Este archivo mezcla SQL con comandos de la CLI de sqlite3 (empiezan
-- con punto). Ejecutar desde la carpeta movil/:
--
--     sqlite3 foodstore_movil.db < importar_snapshot.sql
--
-- El CSV se genera en PostgreSQL con:
--     \copy (SELECT * FROM v_snapshot_movil ORDER BY producto_id) TO 'servidor_snapshot.csv' CSV HEADER
--
-- --skip 1 saltea el encabezado. La tabla snapshot_servidor es STRICT y
-- guarda los booleanos como TEXT ('t'/'f') porque así los exporta psql.
-- =====================================================================

PRAGMA foreign_keys = ON;

DELETE FROM snapshot_servidor;

.import --csv --skip 1 servidor_snapshot.csv snapshot_servidor

SELECT 'instantánea importada' AS paso,
       count(*)                AS filas,
       min(fecha_copia)        AS fecha_copia
FROM   snapshot_servidor;
