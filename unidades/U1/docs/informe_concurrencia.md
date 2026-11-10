# Informe de concurrencia — Food Store
# Explicacion de la IA OpenCode

## Escenario 1 — Lectura no repetible

| Campo | Contenido |
|---|---|
| Escenario | Lectura no repetible |
| Cómo se reprodujo | Sesión A: `BEGIN ISOLATION LEVEL READ COMMITTED; SELECT stock FROM producto WHERE id=1;` (25) → Sesión B: `UPDATE producto SET stock=stock-5 WHERE id=1; COMMIT;` → Sesión A repite el mismo SELECT |
| Qué se observó | La 2ª lectura de A cambió de 25 a 20 dentro de la misma transacción. Repitiendo con `SERIALIZABLE`, la 2ª lectura se mantuvo en el valor previo al COMMIT de B |
| Explicación de la IA (OpenCode) | Fenómeno: Lectura No Repetible (Non-repeatable Read). En READ COMMITTED, cada SELECT ve el estado más reciente confirmado (último COMMIT). Como Sesión B hizo COMMIT entre los dos SELECTs de A, el segundo ve el valor actualizado. Nivel de aislamiento que lo evita: REPEATABLE READ (o SERIALIZABLE) — la transacción toma un snapshot al inicio (primer SELECT), y todas las lecturas subsiguientes ven ese snapshot congelado. SERIALIZABLE hace lo mismo y además detecta conflictos de serialización. Tabla comparativa: READ COMMITTED sufre tanto lectura no repetible como phantom reads; REPEATABLE READ y SERIALIZABLE previenen ambas (en PostgreSQL específicamente, gracias a su implementación MVCC, aunque el estándar SQL no lo exige para REPEATABLE READ) |
| Verificación en el motor | Repetido con `SERIALIZABLE`: la 2ª lectura de A no vio el cambio confirmado por B |
| Conclusión | La explicación se confirmó en el motor real. SERIALIZABLE (o REPEATABLE READ, por la implementación MVCC de Postgres) resuelve la lectura no repetible |

## Escenario 2 — Espera por bloqueo

| Campo | Contenido |
|---|---|
| Escenario | Espera por bloqueo |
| Cómo se reprodujo | Stock del producto 3 reseteado a 1. Sesión A: `BEGIN; SELECT stock, disponible FROM producto WHERE id=3 FOR UPDATE;` (sin COMMIT) → Sesión B: `CALL sp_crear_pedido(3, 'EFECTIVO', '[{"producto_id":3,"cantidad":1}]'::jsonb);` |
| Qué se observó | B quedó esperando mientras A tenía el lock. Al hacer A `UPDATE producto SET stock=stock-1 WHERE id=3; COMMIT;`, B se destrabó y devolvió `ERROR: Stock insuficiente (producto 3): hay 0, se piden 1` |
| Explicación de la IA (OpenCode) | Mecanismo: Bloqueo de fila con SELECT ... FOR UPDATE (row-level lock, bloqueo pesimista). Adquiere un lock exclusivo sobre la fila seleccionada; otras transacciones que intenten FOR UPDATE, UPDATE o DELETE sobre esa misma fila quedan bloqueadas hasta que se libera (COMMIT/ROLLBACK) — un SELECT sin FOR UPDATE no se bloquea, por MVCC. sp_crear_pedido usa el mismo patrón internamente, por lo que compone correctamente con el lock tomado manualmente por la Sesión A. Sin FOR UPDATE, dos sesiones podrían leer el mismo stock viejo, ambas decidir que hay stock, y ambas descontar — resultando en sobreventa |
| Verificación en el motor | Confirmado directamente en la ejecución: B esperó hasta el COMMIT de A, y al continuar vio el stock ya descontado, rechazando la venta |
| Conclusión | El mecanismo de bloqueo (`FOR UPDATE`) evita la sobreventa al serializar el acceso concurrente a la misma fila |

## Escenario 3 — Lectura fantasma

| Campo | Contenido |
|---|---|
| Escenario | Lectura fantasma |
| Cómo se reprodujo | Sesión A: `BEGIN ISOLATION LEVEL READ COMMITTED; SELECT count(*) FROM pedido WHERE estado='PENDIENTE';` (2) → Sesión B: `CALL sp_crear_pedido(1, 'EFECTIVO', '[{"producto_id":1,"cantidad":1}]'::jsonb);` → Sesión A repite el mismo COUNT |
| Qué se observó | La 2ª lectura de A cambió de 2 a 3, porque el pedido insertado por B cumplía la condición del WHERE. Repitiendo con `SERIALIZABLE`, la 2ª lectura se mantuvo en 3 |
| Explicación de la IA (OpenCode) | Fenómeno: Lectura Fantasma (Phantom Read). En READ COMMITTED, cada sentencia ve un snapshot fresco de los datos confirmados; el INSERT de Sesión B crea una fila nueva que cumple el WHERE, y esa fila "aparece" al repetir el COUNT — a diferencia de la lectura no repetible (que cambia el valor de filas existentes), acá cambia el conjunto de filas que cumplen un predicado. Nivel que lo evita: SERIALIZABLE, único que lo garantiza en el estándar SQL. Dato específico de PostgreSQL: REPEATABLE READ también previene phantom reads en la práctica gracias a MVCC y snapshot isolation, aunque el estándar SQL no lo exige — en otros motores (MySQL, SQL Server, Oracle) REPEATABLE READ no lo previene |
| Verificación en el motor | Repetido con `SERIALIZABLE`: la 2ª lectura de A se mantuvo estable en 3 pese a la actividad de B |
| Conclusión | La explicación se confirmó en el motor real. SERIALIZABLE resuelve la lectura fantasma (y REPEATABLE READ también, en esta implementación puntual de PostgreSQL) |