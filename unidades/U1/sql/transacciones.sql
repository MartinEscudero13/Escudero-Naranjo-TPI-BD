-- =====================================================================
-- Martin Escudero y Lautaro Naranjo
-- Food Store — transacciones.sql
-- Escenarios transaccionales y de concurrencia.
-- Ejecutar después de schema.sql + data.sql + objects.sql.
-- Los bloques marcados "SESIÓN A" / "SESIÓN B" requieren dos conexiones
-- psql simultáneas (dos terminales abiertas contra la misma base).
-- =====================================================================


-- =====================================================================
-- 1) ATOMICIDAD
-- sp_crear_pedido con un ítem inválido: no debe quedar ni el pedido
-- ni ninguno de sus detalles (rollback automático por propagación de
-- la excepción, ya que el PROCEDURE corre dentro de la transacción
-- implícita de CALL).
-- =====================================================================

-- Estado antes: contar pedidos y detalles
SELECT count(*) AS pedidos_antes  FROM pedido;
SELECT count(*) AS detalles_antes FROM detalle_pedido;

-- Ítem con producto inexistente (id 999) -> debe lanzar excepción
CALL sp_crear_pedido(
     2,
     'EFECTIVO',
     '[{"producto_id":1,"cantidad":1},
       {"producto_id":999,"cantidad":1}]'::jsonb);
-- ERROR esperado: "Producto 999 inexistente o eliminado"

-- Ítem con cantidad 0 -> también debe lanzar excepción
CALL sp_crear_pedido(
     2,
     'EFECTIVO',
     '[{"producto_id":1,"cantidad":0}]'::jsonb);
-- ERROR esperado: "Cantidad inválida (0) para producto 1"

-- Estado después: los conteos deben ser IGUALES a los de "antes"
SELECT count(*) AS pedidos_despues  FROM pedido;
SELECT count(*) AS detalles_despues FROM detalle_pedido;
-- Conclusión: ni el pedido inválido ni sus líneas quedaron persistidos.


-- =====================================================================
-- 2) TRANSACCIÓN MANUAL: COMMIT vs ROLLBACK
-- =====================================================================

-- 2.a) Secuencia con COMMIT: el cambio queda confirmado
BEGIN;
    UPDATE producto SET stock = stock + 50 WHERE id = 8;  -- agua sin gas
COMMIT;
SELECT id, nombre, stock FROM producto WHERE id = 8;  -- stock aumentado

-- 2.b) Secuencia con ROLLBACK: el cambio se descarta
BEGIN;
    UPDATE producto SET stock = 0 WHERE id = 8;
    SELECT id, nombre, stock FROM producto WHERE id = 8;  -- stock = 0 (dentro de la tx)
ROLLBACK;
SELECT id, nombre, stock FROM producto WHERE id = 8;  -- vuelve al valor anterior al ROLLBACK
-- Conclusión: COMMIT hace permanente el cambio; ROLLBACK lo revierte
-- por completo, como si la transacción nunca hubiera ocurrido.


-- =====================================================================
-- 3) AISLAMIENTO: lectura no repetible (READ COMMITTED vs SERIALIZABLE)
-- Requiere dos sesiones psql simultáneas.
-- =====================================================================

-- --- SESIÓN A ---------------------------------------------------------
BEGIN ISOLATION LEVEL READ COMMITTED;
    SELECT stock FROM producto WHERE id = 1;  -- ej: devuelve 25
    -- Dejar la transacción ABIERTA en este punto y pasar a la Sesión B.

-- --- SESIÓN B (mientras A sigue abierta) -------------------------------
BEGIN;
    UPDATE producto SET stock = stock - 5 WHERE id = 1;
COMMIT;

-- --- SESIÓN A (continúa) ----------------------------------------------
    SELECT stock FROM producto WHERE id = 1;  -- con READ COMMITTED, ahora
                                               -- ve el valor modificado por B:
                                               -- lectura no repetible.
COMMIT;

-- Repetir el mismo experimento pero abriendo la Sesión A con:
--   BEGIN ISOLATION LEVEL SERIALIZABLE;
-- En SERIALIZABLE, la segunda lectura dentro de A sigue viendo el valor
-- original (25) mientras A no confirme; si A luego intenta escribir
-- sobre esa misma fila, PostgreSQL puede abortarla con un error de
-- serialización, obligando a reintentar. Así se elimina la anomalía.


-- =====================================================================
-- 4) BLOQUEOS: SELECT ... FOR UPDATE evita la sobreventa
-- Requiere dos sesiones psql simultáneas. Producto con stock = 1
-- para forzar el conflicto (ejecutar antes en una sola sesión):
-- =====================================================================
UPDATE producto SET stock = 1, disponible = TRUE WHERE id = 3;  -- napolitana

-- --- SESIÓN A ---------------------------------------------------------
BEGIN;
    SELECT stock, disponible FROM producto
    WHERE id = 3 FOR UPDATE;    -- toma el bloqueo de la fila
    -- No hacer COMMIT todavía: pasar a la Sesión B.

-- --- SESIÓN B (mientras A tiene el bloqueo) -----------------------------
CALL sp_crear_pedido(
     3,
     'EFECTIVO',
     '[{"producto_id":3,"cantidad":1}]'::jsonb);
-- La Sesión B queda ESPERANDO: sp_crear_pedido también hace
-- SELECT ... FOR UPDATE sobre el producto 3 y no puede tomar el bloqueo
-- hasta que A libere la fila.

-- --- SESIÓN A (continúa y libera el bloqueo) -----------------------------
    UPDATE producto SET stock = stock - 1 WHERE id = 3;
COMMIT;
-- Al confirmar A, la Sesión B se desbloquea, lee stock = 0 y su propia
-- validación de sp_crear_pedido rechaza la venta ("Stock insuficiente").
-- Sin el FOR UPDATE, ambas sesiones podrían leer stock = 1 al mismo
-- tiempo, vender las dos y dejar el stock en negativo (sobreventa).

-- Verificación final: el stock nunca queda negativo
SELECT id, nombre, stock FROM producto WHERE id = 3;



