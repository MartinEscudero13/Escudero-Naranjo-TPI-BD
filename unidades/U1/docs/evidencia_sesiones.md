# Evidencia de sesiones — Reproducción real de anomalías de concurrencia

> Transcripciones reales de las sesiones psql ejecutadas contra `copia_trabajo`
> durante la Parte 2 del TP, capturadas en el momento de la ejecución.

## Escenario 1 — Lectura no repetible

Ejecutado en dos terminales reales contra `copia_trabajo`. Resultado observado
en el momento: la Sesión A leyó `stock=25` en la primera lectura; tras el
`UPDATE ... COMMIT` de la Sesión B, la segunda lectura (misma transacción,
READ COMMITTED) devolvió `stock=20`. Repetido con `SERIALIZABLE`, la segunda
lectura se mantuvo en el valor previo al COMMIT de B, confirmando que el
nivel de aislamiento evita la anomalía.

(Nota: en este escenario los valores se registraron en el momento de la
ejecución sin capturar el prompt completo de psql; los Escenarios 2 y 3
sí incluyen la transcripción literal completa.)

## Escenario 2 — Espera por bloqueo

Transcripción real (Sesión A abre el lock, Sesión B lo espera y se destraba):

```
copia_trabajo=*# SELECT stock, disponible FROM producto WHERE id = 3 FOR UPDATE;
 stock | disponible
-------+------------
     1 | t

-- (Sesión B, mientras A mantiene el lock, queda esperando en:)
CALL sp_crear_pedido(3, 'EFECTIVO', '[{"producto_id":3,"cantidad":1}]'::jsonb);

-- (Sesión A libera el lock:)
copia_trabajo=*# UPDATE producto SET stock = stock - 1 WHERE id = 3;
UPDATE 1
copia_trabajo=*# COMMIT;
COMMIT

-- (Sesión B se destraba y devuelve:)
ERROR:  Stock insuficiente (producto 3): hay 0, se piden 1
CONTEXTO:  función PL/pgSQL sp_crear_pedido(bigint,forma_pago,jsonb) en la línea 47 en RAISE
```

## Escenario 3 — Lectura fantasma

Transcripción real, literal, tal como se ejecutó:

```
copia_trabajo=# BEGIN ISOLATION LEVEL READ COMMITTED;
BEGIN
copia_trabajo=*# SELECT count(*) FROM pedido WHERE estado = 'PENDIENTE';
 count
-------
     2
(1 fila)
copia_trabajo=*# SELECT count(*) FROM pedido WHERE estado = 'PENDIENTE';
 count
-------
     3
(1 fila)
copia_trabajo=*# COMMIT;
COMMIT
copia_trabajo=# BEGIN ISOLATION LEVEL SERIALIZABLE;
BEGIN
copia_trabajo=*# SELECT count(*) FROM pedido WHERE estado = 'PENDIENTE';
 count
-------
     3
(1 fila)
copia_trabajo=*# SELECT count(*) FROM pedido WHERE estado = 'PENDIENTE';
 count
-------
     3
(1 fila)
copia_trabajo=*# COMMIT;
COMMIT
```

(Entre la primera y segunda lectura de cada bloque, la Sesión B ejecutó
`CALL sp_crear_pedido(1, 'EFECTIVO', '[{"producto_id":1,"cantidad":1}]'::jsonb);`
insertando un pedido nuevo en estado PENDIENTE.)