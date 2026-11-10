# spec: vista_materializada_facturacion
**Objetivo:** reporte agregado costoso "facturación por categoría y mes"
(analítica B: 4 JOIN + GroupAggregate sobre 400k detalles, ~330 ms por
ejecución) servido en milisegundos desde una foto precalculada.
**Consulta materializada:**
  SELECT c.nombre AS categoria, date_trunc('month', ped.fecha)::date AS mes,
         SUM(dp.subtotal) AS facturado, COUNT(*) AS lineas
  FROM detalle_pedido dp JOIN pedido ped ON ped.id = dp.pedido_id
  JOIN producto pr ON pr.id = dp.producto_id
  JOIN categoria c ON c.id = pr.categoria_id
  WHERE dp.eliminado = FALSE AND ped.eliminado = FALSE
  GROUP BY 1, 2;
Claves: WITH DATA (reporte consultable de inmediato); índice único
(categoria, mes) para permitir a futuro REFRESH CONCURRENTLY (exige una
unique index sobre la MV); el GROUP BY 1,2 garantiza unicidad.
**Frecuencia de uso:** tablero mensual consultado muchas veces por día, los datos
cambian con cada venta pero el reporte se lee por mes cerrado.
**Criterio de aceptación:** SELECT * FROM la MV < 5 ms frente a ~330 ms de la
consulta original, y REFRESH MATERIALIZED VIEW CONCURRENTLY funciona.
