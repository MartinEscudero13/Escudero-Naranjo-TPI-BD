# Code review con IA — scripts de la cursada

**Herramienta:** OpenCode, agente Plan.  
**Alcance:** `schema.sql`, `data.sql`, `objects.sql`, `queries.sql`,
`transacciones.sql`, `optimizacion_parte2.sql` y los scripts de TP8.  
**Evidencia de ejecución:** `docs/evidencias/code_review.txt`.

La IA propuso hallazgos; cada uno se leyó, se ejecutó contra una copia
(`foodstore_tp8`) y se decidió. No se aceptó nada sin comprobación.

## Tabla de hallazgos

| # | Unidad | Archivo | Hallazgo | Decisión | Motivo / verificación |
|---|---|---|---|---|---|
| 1 | U1/U2 | `objects.sql` → `sp_crear_pedido` | No valida `producto_id` duplicados en el JSON; el error final es `duplicate key value violates unique constraint "detalle_pedido_pedido_id_producto_id_key"` | **Corregido** en `servidor/mejoras/sp_crear_pedido_v2.sql` | El original deja el mensaje técnico; v2 lanza `El pedido tiene productos duplicados: 1`. En ambos casos los conteos quedan en 5 pedidos / 9 detalles / stock 350: la transacción revierte. v2 también ordena los locks por `producto_id` para evitar deadlocks. Ver §1. |
| 2 | U2 | `data.sql` | El pedido 5 (baja lógica) tiene `total = 700.00`, pero su única línea está `eliminado = TRUE`; `calcular_total_pedido(5)` devuelve `0.00` | **Aceptado y documentado** | El seed existe para probar HU-PED-04 (baja lógica); no se corrige para no romper el caso de la unidad. Queda como deuda de calidad de datos. Ver §2. |
| 3 | U3 | `schema.sql` | `ix_usuario_mail_vigente` es redundante: `usuario.mail` ya tiene `UNIQUE` global (`usuario_mail_key`) que cubre la búsqueda | **Corregido en copia** (drop del índice) | Plan antes: `Index Scan using ix_usuario_mail_vigente` (0.134 ms). Plan después: `Index Scan using usuario_mail_key` (0.080 ms). Mismo resultado, menos costo de escritura. Se restaura al final de la prueba. Ver §3. |
| 4 | U3 | `optimizacion_parte2.sql` | El índice parcial `ix_q2_pedido_usuario_vig` no mejora Q2: mismo `Nested Loop`, 12 filas, 0.323 ms → 0.653 ms | **Descartado con fundamento** | No se reincorpora el índice: agrega escritura sin cambio de plan. Evidencia: `planes/q2_antes.txt`, `planes/q2_despues.txt`, `informe_semana3.md` §2. |
| 5 | U5 | `data.sql` / `schema.sql` | `usuario.contrasena` guarda valores tipo `hash_ana`, de 7–11 caracteres; no son hashes reales | **Aceptado; fuera de alcance** | Son datos ficticios de laboratorio. En producción la columna debe guardar bcrypt/argon2 y la app no debe loguear la contraseña. Ver §5. |
| 6 | U1/U2 | `queries.sql` | Mezcla DML (`INSERT`, `UPDATE`, `CALL`) con consultas de lectura; la segunda corrida falla por `UNIQUE` | **Descartado con fundamento** | El enunciado pide una consulta por historia de usuario, incluidas altas y bajas; el README indica correr el script después de resetear la base. Separarlo en “solo lectura” perdería la cobertura de las HU. Se documenta la regla de ejecución única. Ver §6. |

## 1. Duplicados en `sp_crear_pedido` (corregido)

**Comando con el procedimiento original:**

```sql
CALL sp_crear_pedido(
  2, 'EFECTIVO',
  '[{"producto_id":1,"cantidad":1},{"producto_id":1,"cantidad":2}]'::jsonb
);
```

**Resultado:** `ERROR: duplicate key value violates unique constraint
"detalle_pedido_pedido_id_producto_id_key"`. Los conteos antes y después
son `5 / 9 / 350` (pedidos / detalles / stock): la transacción revierte,
pero el mensaje no explica el problema de negocio.

**Comando con v2:**

```sql
CALL sp_crear_pedido_v2(
  2, 'EFECTIVO',
  '[{"producto_id":1,"cantidad":1},{"producto_id":1,"cantidad":2}]'::jsonb
);
```

**Resultado:** `ERROR: El pedido tiene productos duplicados: 1`. Los
conteos siguen en `5 / 9 / 350`.

**Prueba positiva:** un pedido con productos 1 y 7 dentro de
`BEGIN … ROLLBACK` muestra `6 / 11 / 347` dentro de la transacción y
vuelve a `5 / 9 / 350` después del `ROLLBACK`. El parche no altera el
resultado de un pedido válido.

**Extra del parche:** el `FOR … IN SELECT` ordena por `producto_id` antes
de tomar los `FOR UPDATE`. El original toma los locks en el orden del JSON;
dos pedidos con los mismos productos en orden inverso podían quedar
esperándose mutuamente. La prueba concurrente de dos sesiones no se pudo
reproducir en el entorno de un solo backend, pero el orden determinista se
verifica por inspección y la prueba positiva confirma que no cambia el
resultado.

## 2. Pedido 5 con total inconsistente (aceptado)

```sql
SELECT p.id, p.total, calcular_total_pedido(p.id) AS total_calculado
FROM   pedido p
WHERE  p.eliminado = TRUE;
```

```text
id | total  | total_calculado
 5 | 700.00 |           0.00
```

**Decisión:** aceptado y documentado. El pedido 5 se usa para probar la
baja lógica de HU-PED-04; su línea está eliminada y el total materializado
quedó en 700.00. No se corrige el seed para no romper esa prueba. En un
sistema real, la baja lógica de un detalle debería recalcular el total o
marcar el pedido como inconsistente.

## 3. Índice redundante en `usuario.mail` (corregido en copia)

```sql
EXPLAIN (ANALYZE, BUFFERS)
SELECT id, nombre, apellido
FROM   usuario
WHERE  mail = 'juan.perez@mail.com'
  AND  eliminado = FALSE;
```

**Antes:** `Index Scan using ix_usuario_mail_vigente`, 0.134 ms.  
**Después de `DROP INDEX ix_usuario_mail_vigente`:** `Index Scan using
usuario_mail_key`, 0.080 ms.

El `UNIQUE(mail)` ya garantiza integridad y cubre la búsqueda. El índice
parcial solo agrega una estructura de escritura. Se eliminó en la copia y
se restauró al final para dejar la base como estaba.

## 4. Índice de Q2 descartado (con medición)

La Unidad 3 propuso `ix_q2_pedido_usuario_vig` para el historial por
usuario. La medición con carga masiva dio:

| Consulta | Antes | Después | Plan |
|---|---:|---:|---|
| Q2 — historial usuario 42 | 0.323 ms | 0.653 ms | mismo `Nested Loop` + `Bitmap Heap Scan`, 12 filas |

**Decisión:** descartado. El índice no cambió el plan y agregó costo de
escritura. No se reincorpora. Evidencia en `planes/q2_antes.txt` y
`planes/q2_despues.txt`.

## 5. Contraseñas de seed (aceptado, fuera de alcance)

```sql
SELECT id, nombre, length(contrasena) AS largo, contrasena
FROM   usuario ORDER BY id;
```

Los valores `hash_ana`, `hash_juan`, etc. tienen 7–11 caracteres: son
marcadores de laboratorio, no hashes. **Decisión:** aceptado y
documentado. En producción se debe usar bcrypt/argon2 y nunca registrar la
contraseña en claro. La autenticación está fuera del alcance del TP8.

## 6. `queries.sql` no idempotente (descartado con fundamento)

La segunda corrida de `queries.sql` falla con
`duplicate key value violates unique constraint "categoria_nombre_key"`.
**Decisión:** descartado. El script cumple el requisito de una consulta por
historia de usuario, incluidas altas y bajas; el README indica ejecutarlo
después de resetear la base. Convertirlo en solo lectura perdería la
cobertura de HU-CAT-02, HU-USR-02 y HU-PED-02. Se deja documentada la regla
“una corrida por reset”.

## Conclusión

Se revisaron seis hallazgos de cuatro unidades (U1, U2, U3 y U5). Dos se
corrigieron con parche probado, dos se aceptaron y documentaron, y dos se
descartaron con medición o con fundamento de alcance. Ningún hallazgo se
aceptó sin ejecutar una consulta o un plan en la base.
