# Diseño — U4 · FNBC y desnormalización controlada

**Proyecto:** Food Store · **Unidad:** 4 · **Equipo:** Escudero / Naranjo

## 1. Dependencias funcionales y claves

Partimos de `R(LoteID, DepositoID, ResponsableControlID)`.

| DF | Regla | Determinante | ¿Superclave? |
|---|---|---|---|
| DF1 | `{LoteID, DepositoID} → ResponsableControlID` | PK declarada | Sí |
| DF2 | `ResponsableControlID → DepositoID` | `ResponsableControlID` | **No** |

Clausuras:

- `{LoteID, DepositoID}+ = R` → superclave minimal.
- `{LoteID, ResponsableControlID}+ = R` → segunda clave candidata.
- `{ResponsableControlID}+ = {ResponsableControlID, DepositoID}` → no alcanza `LoteID`.

Los tres atributos son primos. Por eso la relación está en 3FN pero **no en FNBC**: DF2 es no trivial y su determinante no es superclave.

## 2. Descomposición

Se aplica el algoritmo de descomposición de FNBC sobre DF2:

```
R1(ResponsableControlID, DepositoID)     PK ResponsableControlID
R2(LoteID, ResponsableControlID)         PK (LoteID, ResponsableControlID)
```

- `R1` queda en FNBC: el único determinante no trivial es la PK.
- `R2` queda en FNBC: el único determinante no trivial es la PK compuesta.
- La reunión es **sin pérdida** porque el atributo común `ResponsableControlID` es clave primaria en `R1`.
- `R2.ResponsableControlID` referencia `R1` para preservar la dependencia y evitar un responsable sin depósito.

## 3. Estrategia de migración

```
BEGIN
  ├─ verificar precondiciones (legado existe, no migrado)
  ├─ CREATE TABLE control_lote_almacen_respaldo AS SELECT * FROM control_lote_almacen
  ├─ ALTER TABLE control_lote_almacen RENAME TO control_lote_almacen_legado
  ├─ CREATE TABLE responsable_deposito / lote_responsable
  ├─ CREATE VIEW v_control_lote_almacen
  ├─ INSERT ... SELECT DISTINCT  (R1)
  ├─ INSERT ... SELECT           (R2)
  ├─ verificar conteos + doble EXCEPT + DF2
  └─ COMMIT
```

El legado **no se borra**: se renombra y queda como fuente de auditoría. La vista de compatibilidad permite que las consultas existentes sigan funcionando.

### Por qué transaccional

Si la verificación falla, `RAISE EXCEPTION` aborta la transacción y la base vuelve al estado previo. No queda un esquema a medio migrar.

### Por qué el respaldo

El rollback no reconstruye los datos “a mano”: compara la tabla restaurada contra `control_lote_almacen_respaldo`. Así se demuestra que la reversión no perdió ni inventó filas.

## 4. Plan de reversión

`02_rollback_fnbc.sql`:

```
BEGIN
  ├─ verificar que la migración está aplicada y que existe el respaldo
  ├─ DROP VIEW v_control_lote_almacen
  ├─ DROP TABLE lote_responsable / responsable_deposito
  ├─ ALTER TABLE control_lote_almacen_legado RENAME TO control_lote_almacen
  ├─ verificar igualdad contra control_lote_almacen_respaldo
  └─ COMMIT
```

La instantánea se conserva después del rollback para auditoría. Si se desea limpiar, se elimina en un paso manual posterior.

## 5. Desnormalización controlada

La consulta del top-5 de categorías del día agrega ~400k detalles y tarda ~52 ms (rango 52–66 ms). Se eligió una vista materializada:

```
mv_ventas_dia_categoria(fecha, categoria, total_vendido, lineas)
```

- Índice único `(fecha, categoria)` para `REFRESH ... CONCURRENTLY`.
- Refresco cada minuto o a demanda del panel.
- Reversible con `DROP`: las tablas operativas siguen siendo la fuente de verdad.
- Auditoría con doble `EXCEPT` contra la consulta base.

Resultado medido: **0,083 ms** para el corte del día (factor ~600–1000), con 4 filas idénticas.

## 6. Riesgos y mitigaciones

| Riesgo | Mitigación |
|---|---|
| Migración parcial por fallo a mitad | Transacción única + `ON_ERROR_STOP` + verificación con `RAISE EXCEPTION`. |
| Pérdida de filas | Doble `EXCEPT` + conteos + instantánea. |
| Responsable con dos depósitos | PK en `responsable_deposito` + verificación de DF2. |
| Consultas viejas apuntando al legado | Vista `v_control_lote_almacen` con la misma forma. |
| `REFRESH CONCURRENTLY` dentro de una transacción | Se ejecuta fuera de transacción; documentado en el script de desnormalización. |
