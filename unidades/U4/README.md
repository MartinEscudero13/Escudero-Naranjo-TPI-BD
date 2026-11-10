# U4 — Normalización avanzada y desnormalización controlada

**Proyecto:** Food Store · **Equipo:** Escudero / Naranjo · **Motor:** PostgreSQL 16+ (probado en 18.6)

## Objetivo

Refactorizar un esquema heredado con redundancias (`ControlLoteAlmacen`) hasta FNBC, migrar los datos sin pérdida dentro de una transacción reversible y documentar una desnormalización controlada.

## Artefactos

| Artefacto | Ruta | Qué contiene |
|---|---|---|
| Esquema legado | `sql/00_preparar_legado.sql` | Tablas maestras, instancia de ejemplo y relación con DF2 |
| Migración FNBC | `sql/01_migrar_fnbc_transaccional.sql` | Descomposición, vista de compatibilidad, verificación y `COMMIT` |
| Rollback | `sql/02_rollback_fnbc.sql` | Reversión verificada contra la instantánea |
| Script original del TP | `sql/tp_fnbc_control_lote.sql` | Versión de entrega de la unidad (referencia) |
| Desnormalización | `sql/tp_desnormalizacion_top_categorias.sql` | Vista materializada + índice único + auditoría |
| Spec Kiro | `docs/kiro/requirements.md`, `design.md`, `tasks.md` | Requisitos EARS, diseño y checklist |
| Evidencia | `docs/evidencia_migracion_rollback.txt` | Salida real de ida, rollback y re-migración |
| Informe | `docs/Informe_TP_U4_FoodStore_Escudero_Naranjo.docx` | Informe de la unidad |
| DUIA | `docs/duia_u4.md` | Uso de IA y decisiones humanas |
| Planes | `planes/plan_antes.txt`, `plan_despues.txt` | `EXPLAIN ANALYZE` de la consulta base y de la MV |

## Reproducción

```powershell
# Base de prueba (nunca sobre foodstore)
createdb -T foodstore foodstore_u4

psql -d foodstore_u4 -v ON_ERROR_STOP=1 -f sql/00_preparar_legado.sql
psql -d foodstore_u4 -v ON_ERROR_STOP=1 -f sql/01_migrar_fnbc_transaccional.sql
psql -d foodstore_u4 -v ON_ERROR_STOP=1 -f sql/02_rollback_fnbc.sql
psql -d foodstore_u4 -v ON_ERROR_STOP=1 -f sql/01_migrar_fnbc_transaccional.sql
```

Salida esperada:

```text
NOTICE:  Migración FNBC verificada: 3 filas, doble EXCEPT = 0, DF2 OK
...
NOTICE:  Rollback verificado: 3 filas restauradas, diferencias = 0
```

## Resultados

| Verificación | Resultado |
|---|---|
| Filas del legado | 3 |
| Filas de `responsable_deposito` (R1) | 2 |
| Filas de `lote_responsable` (R2) | 3 |
| Vista de compatibilidad | 3 |
| Doble `EXCEPT` | 0 en ambos sentidos |
| Responsables con dos depósitos | 0 |
| Rollback | 3 filas restauradas, diferencias 0 |
| Re-migración posterior | OK |

## Decisiones

- Se **renombra** el legado en lugar de borrarlo: la migración queda auditable y el rollback es real.
- La instantánea `control_lote_almacen_respaldo` es la referencia del rollback; no se reconstruye a mano.
- La vista de compatibilidad conserva la forma original para no romper consultas existentes.
- La desnormalización se implementa como vista materializada reversible, no como columnas duplicadas en las tablas operativas.
- `REFRESH MATERIALIZED VIEW CONCURRENTLY` exige un índice único; se creó `ux_mv_ventas_dia_cat`.

## Evidencia

- `docs/evidencia_migracion_rollback.txt` — ejecución real del 2026-11-09 sobre PostgreSQL 18.6.
- `planes/plan_antes.txt` y `planes/plan_despues.txt` — 52,106 ms → 0,083 ms.
- `docs/kiro/` — especificación completa.
