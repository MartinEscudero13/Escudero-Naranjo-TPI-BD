-- =====================================================================
-- Food Store — TP8 · Unidad 8
-- Vista de instantánea para la tablet (PostgreSQL de PRUEBAS)
--
-- La tablet no se conecta a PostgreSQL: recibe un CSV con esta vista.
-- Se exportan TODOS los productos, incluso los dados de baja lógica o
-- no disponibles, porque el semáforo necesita distinguir "no existe"
-- de "existe pero fue dado de baja".
--
-- El precio viaja en centavos (entero) para evitar errores de punto
-- flotante en SQLite. El stock es el "stock visto" en el momento de la
-- copia; la tablet nunca lo descuenta.
-- =====================================================================

CREATE OR REPLACE VIEW v_snapshot_movil AS
SELECT
    p.id                                AS producto_id,
    p.nombre                            AS nombre,
    (p.precio * 100)::BIGINT            AS precio_centavos,
    p.stock                             AS stock,
    p.disponible                        AS disponible,
    p.eliminado                         AS eliminado,
    CURRENT_DATE                        AS fecha_copia
FROM producto p;

-- Exportación (ejecutar desde psql):
-- \copy (SELECT * FROM v_snapshot_movil ORDER BY producto_id) TO 'servidor_snapshot.csv' CSV HEADER
--
-- En el CSV de psql los booleanos salen como t/f. La tabla
-- snapshot_servidor de SQLite los guarda como TEXT y el script de carga
-- los normaliza a 0/1. Así se evita perder la información y se puede
-- comprobar el caso "dado de baja".
