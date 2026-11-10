# spec: indice_pedido_usuario
**Objetivo:** acelerar el historial de pedidos por usuario (HU-PED-01 / v_pedidos_resumen).
**Consulta afectada:**
  SELECT id, usuario, fecha, estado, forma_pago, total FROM v_pedidos_resumen
  WHERE usuario_id = :uid ORDER BY id;
**Columnas candidatas:** pedido.usuario_id (existe ix_pedido_usuario_id completo,
sin filtro de vigencia; el 99% de las lecturas filtra eliminado = FALSE).
**Frecuencia:** alta (cada ingreso a "mis pedidos").
**Criterio de aceptación:** el plan usa Index Scan / Bitmap sobre pedido con
condición de vigencia en el Index Cond y mejora o iguala el tiempo del índice
completo, ocupando menos páginas (índice parcial más chico).
**Índice propuesto:** (usuario_id) WHERE eliminado = FALSE.
