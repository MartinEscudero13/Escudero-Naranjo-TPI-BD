# Tareas — Food Store TP8

Orden de generación y verificación. Cada tarea tiene su archivo y su
evidencia. Las tareas se ejecutan después de leer `requirements.md` y
`design.md`.

## Fase 1 — Base de la tablet

- [x] **T1.1** Definir qué datos viajan y quién es la fuente de verdad.
      → `docs/informe.md` §1.a.
- [x] **T1.2** Crear `movil/schema_sqlite.sql` con `PRAGMA foreign_keys = ON;`,
      cuatro tablas `STRICT`, centavos enteros, `CHECK` de estados y formas
      de pago, PK/FK y la tabla de staging `snapshot_servidor`.
- [x] **T1.3** Crear `movil/importar_snapshot.sql` y
      `movil/recargar_catalogo.sql` (UPSERT + baja lógica local).
- [x] **T1.4** Crear `movil/pruebas_sqlite.sql`: borrador con `COMMIT`,
      operación con `ROLLBACK`, C1 y C7.
- [x] **T1.5** Ejecutar las pruebas y guardar la salida en
      `docs/evidencias/pruebas_sqlite.txt`.

## Fase 2 — Instantánea y semáforo

- [x] **T2.1** Crear `servidor/v_snapshot_movil.sql` y exportar
      `movil/servidor_snapshot.csv` con `\copy`.
- [x] **T2.2** Importar el CSV en `snapshot_servidor` y cargar
      `producto_cache`. Anotar la fecha de copia.
- [x] **T2.3** Crear `movil/semaforo.sql` con las vistas
      `v_evaluacion_item` y `v_evaluacion_solicitud`.
- [x] **T2.4** Verificar que solo evalúa `PENDIENTE` y que repetir la
      simulación devuelve `changes() = 0`.

## Fase 3 — Casos C2 a C6

- [x] **T3.1 C5** Borrador sin cambios → `SIMULADO_APROBADO`.
- [x] **T3.2 C3** Napolitana stock 10 / cantidad 11 → `RECHAZADO`.
- [x] **T3.3 C2** Fugazzeta 350000; servidor sube a 390000 → `CONFLICTO`.
      Cliente acepta 390000 + UUID nuevo → `SIMULADO_APROBADO`.
- [x] **T3.4 C4** Jamón y queso; servidor da de baja lógica → `RECHAZADO`.
      Recargar catálogo: la fila queda con `eliminado = 1`, no aparece en
      `v_catalogo_disponible`.
- [x] **T3.5 C6** Reenviar el mismo UUID → error de PK; repetir el semáforo
      no reevalúa.
- [x] **T3.6** Guardar la salida completa en
      `docs/evidencias/casos_c2_c6.txt`.
- [x] **T3.7** Ejecutar `verificar_sin_cambios.sql` antes y después:
      pedidos, detalles, stock y total no cambian.

## Fase 4 — Integración y revisión

- [x] **T4.1** Mapa de los tres motores (PostgreSQL, MongoDB U7, SQLite)
      y quién manda sobre cada dato → `docs/informe.md` §3.a.
- [x] **T4.2** Plan de mantenimiento: respaldo/restauración, tablets ante
      un restore viejo, revisión de `CONFLICTO`/`RECHAZADO` →
      `docs/informe.md` §3.b.
- [x] **T4.3** Code review de scripts de la cursada con OpenCode Plan:
      tabla de hallazgos, decisión y verificación →
      `docs/code_review.md` y `docs/evidencias/code_review.txt`.
- [x] **T4.4** Implementar y probar `sp_crear_pedido_v2.sql` y el drop del
      índice redundante.

## Fase 5 — Kiro, bitácora y defensa

- [x] **T5.1** Escribir `requirements.md` (cuatro EARS con caso),
      `design.md` y este `tasks.md`.
- [x] **T5.2** Escribir `docs/bitacora_ia.md` con al menos tres entradas
      (qué se pidió, qué se aceptó, qué se descartó y por qué).
- [x] **T5.3** Escribir `docs/DUIA.md` con la declaración de uso de IA.
- [x] **T5.4** Escribir `README.md` con el orden de creación desde cero.
- [x] **T5.5** Preparar `docs/defensa.md` (10 minutos: mapa, caso en vivo,
      hallazgo de IA).
- [x] **T5.6** Generar `docs/informe.pdf` (máximo 6 páginas) y verificar
      que todas las tablas y evidencias entren en ese límite.

## Criterio de terminado

- `schema_sqlite.sql` crea la base desde cero con FKs activas.
- `pruebas_sqlite.sql` muestra COMMIT, ROLLBACK, C1 y C7.
- C2–C6 dan exactamente el resultado esperado.
- PostgreSQL conserva el mismo conteo de pedidos y stock.
- El informe tiene máximo 6 páginas y cada hallazgo de IA tiene decisión
  y verificación.
