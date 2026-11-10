-- =====================================================================
-- Caso C2 — preparación en el servidor de PRUEBAS
-- Se sube el precio de Fugazzeta de 3500.00 a 3900.00.
-- No se toca el stock ni se crea ningún pedido.
-- =====================================================================
UPDATE producto
SET    precio = 3900.00
WHERE  id = 2;

SELECT id, nombre, precio, stock, disponible, eliminado
FROM   producto
WHERE  id = 2;
