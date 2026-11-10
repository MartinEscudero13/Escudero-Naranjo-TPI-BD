# Evidencias de ejecución

Salidas reales de las pruebas, guardadas para que el informe no dependa de
capturas manuales.

| Archivo | Consigna | Qué muestra |
|---|---|---|
| `pruebas_sqlite.txt` | 1.c | COMMIT, ROLLBACK, C1, C7 y errores esperados |
| `casos_c2_c6.txt` | 2.b / 2.c | C5, C3, C2 (conflicto y aceptación), C4, C6; conteos de PostgreSQL antes y después |
| `code_review.txt` | 3.c | duplicados en `sp_crear_pedido`, pedido 5, índice redundante, Q2, contraseñas de seed y `queries.sql` no idempotente |

Los archivos `.txt` se generaron ejecutando los scripts contra una copia
de la base (`foodstore_tp8` en PostgreSQL y
`movil/casos/foodstore_movil_casos.db` en SQLite). No se editaron a mano
salvo el encabezado de la sección 0 de `casos_c2_c6.txt`, que describe los
comandos de preparación.
