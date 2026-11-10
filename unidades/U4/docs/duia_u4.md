# DUIA — Unidad 4 · Normalización avanzada y desnormalización controlada

**Proyecto:** Food Store · **Equipo:** Escudero / Naranjo · **Herramientas:** OpenCode (Plan/Build), Kiro

## 1. Alcance

La IA se usó para analizar dependencias funcionales, proponer la descomposición en FNBC, revisar el script de migración y redactar el informe. Las mediciones y las decisiones finales son del equipo.

## 2. Prompts representativos

1. **FNBC**
   > “Dada R(LoteID, DepositoID, ResponsableControlID) con PK (LoteID, DepositoID) y las reglas DF1 {LoteID, DepositoID}→ResponsableControlID y DF2 ResponsableControlID→DepositoID: calculá clausuras, claves candidatas, mostrá por qué no está en FNBC y proponé una descomposición sin pérdida. No asumas reglas que no estén en el enunciado.”

2. **Migración reversible**
   > “Reescribí la migración para que corra dentro de BEGIN/COMMIT, tome una instantánea del legado antes de renombrarlo, verifique con doble EXCEPT y falle con RAISE EXCEPTION si hay pérdida. Agregá un script de rollback que restaure el nombre original y compare contra la instantánea.”

3. **Desnormalización**
   > “Con este plan real (Parallel Seq Scan sobre 400k detalles + Hash Join + Sort en disco), proponé una desnormalización controlada para el top-5 de categorías del día. Justificá por qué es reversible y cómo se audita contra la consulta base.”

## 3. Qué se aceptó y qué se descartó

| Salida de IA | Decisión | Verificación |
|---|---|---|
| Descomposición en `responsable_deposito` y `lote_responsable` | **Aceptada** | Doble `EXCEPT` = 0; DF2 verificada |
| Vista de compatibilidad `v_control_lote_almacen` | **Aceptada** | 3 filas reconstruidas |
| Script de migración original en autocommit | **Rechazada** | Se reescribió con `BEGIN/COMMIT` y rollback |
| `CREATE INDEX` sobre la MV sin unicidad | **Rechazada** | `REFRESH CONCURRENTLY` exige índice único; se creó `ux_mv_ventas_dia_cat` |
| Vista materializada `mv_ventas_dia_categoria` | **Aceptada con corrección** | 52,106 ms → 0,083 ms; auditoría con `EXCEPT` |
| Reescribir la consulta base con CTE | **Descartada** | No reducía el Seq Scan; el costo estaba en la agregación |

## 4. Verificación

- Migración y rollback ejecutados sobre `foodstore_u4` (copia de `foodstore`), nunca sobre `foodstore`.
- Evidencia: `docs/evidencia_migracion_rollback.txt` (ida, vuelta y re-migración).
- Medición de la MV: `planes/plan_antes.txt` y `planes/plan_despues.txt`.
- Datos ficticios del seed; no se enviaron datos personales reales a la IA.

## 5. Responsabilidad

Cada script se leyó línea por línea y se ejecutó antes de incorporarlo. Lo que no se pudo verificar en el entorno se declara en el informe de la unidad.
