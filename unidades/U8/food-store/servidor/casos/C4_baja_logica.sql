-- =====================================================================
-- Caso C4 — preparación en el servidor de PRUEBAS
-- Baja lógica de Jamón y queso (id 5). No se borra físicamente ni se
-- toca el stock: solo se marca eliminado y no disponible.
-- =====================================================================
UPDATE producto
SET    eliminado  = TRUE,
       disponible = FALSE
WHERE  id = 5;

SELECT id, nombre, precio, stock, disponible, eliminado
FROM   producto
WHERE  id = 5;
