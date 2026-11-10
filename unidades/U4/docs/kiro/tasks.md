# Tareas — U4 · FNBC y desnormalización controlada

**Proyecto:** Food Store · **Unidad:** 4 · **Equipo:** Escudero / Naranjo

## 1. Análisis

- [x] Relevar DF1 y DF2 con la regla de negocio.
- [x] Calcular clausuras y claves candidatas.
- [x] Identificar DF2 como violación de FNBC.
- [x] Documentar anomalías de inserción, borrado y actualización.

## 2. Refactorización

- [x] Crear `responsable_deposito` con PK en el responsable.
- [x] Crear `lote_responsable` con PK compuesta y FK a `responsable_deposito`.
- [x] Crear la vista de compatibilidad `v_control_lote_almacen`.
- [x] Migrar los datos con `INSERT ... SELECT`.
- [x] Verificar con doble `EXCEPT` (0 filas en ambos sentidos).
- [x] Verificar que ningún responsable quede con dos depósitos.

## 3. Transacción y reversión

- [x] Envolver la migración en `BEGIN … COMMIT`.
- [x] Tomar instantánea `control_lote_almacen_respaldo`.
- [x] Renombrar el legado en lugar de borrarlo.
- [x] Escribir `02_rollback_fnbc.sql`.
- [x] Probar rollback y re-migración sobre `foodstore_u4`.
- [x] Guardar evidencia en `docs/evidencia_migracion_rollback.txt`.

## 4. Desnormalización

- [x] Medir la consulta base (`plan_antes.txt`).
- [x] Crear `mv_ventas_dia_categoria` + índice único.
- [x] Refrescar con `CONCURRENTLY`.
- [x] Medir después (`plan_despues.txt`).
- [x] Auditar con doble `EXCEPT`.

## 5. Entrega

- [x] Spec de Kiro (`requirements.md`, `design.md`, `tasks.md`).
- [x] DUIA de la unidad (`docs/duia_u4.md`).
- [x] Informe de la unidad (`docs/Informe_TP_U4_FoodStore_Escudero_Naranjo.docx`).
- [x] Revisar que el docx incluya la referencia a los scripts transaccionales nuevos (anexo agregado el 2026-11-09).
