# Requisitos — U4 · Normalización avanzada y desnormalización controlada

**Proyecto:** Food Store · **Unidad:** 4 · **Equipo:** Escudero / Naranjo
**Motor:** PostgreSQL 16+ (probado en 18.6) · **Formato:** Kiro (requirements / design / tasks)

## 1. Contexto

El esquema heredado `ControlLoteAlmacen` registra qué responsable controla cada lote en cada depósito. La relación original es:

```
R(LoteID, DepositoID, ResponsableControlID)
PK (LoteID, DepositoID)
```

Reglas de negocio relevadas:

- **DF1:** `{LoteID, DepositoID} → ResponsableControlID` (un lote y depósito tienen un responsable).
- **DF2:** `ResponsableControlID → DepositoID` (cada responsable pertenece a un único depósito).

DF2 tiene un determinante que no es superclave, por lo que la relación **no está en FNBC**.

## 2. Requisitos funcionales (EARS)

### R1 — Descomposición en FNBC
**Cuando** se aplique la refactorización, el sistema **deberá** descomponer `R` en:

- `R1(ResponsableControlID, DepositoID)` con PK `ResponsableControlID`.
- `R2(LoteID, ResponsableControlID)` con PK `(LoteID, ResponsableControlID)`.

**Si** alguna dependencia funcional no trivial queda con un determinante que no es superclave, **entonces** la migración **deberá** rechazarse.

### R2 — Reunión sin pérdida
**Cuando** se consulte `v_control_lote_almacen`, el sistema **deberá** devolver exactamente las mismas filas que el legado, sin agregados ni faltantes (doble `EXCEPT` vacío en ambos sentidos).

### R3 — Migración transaccional
**Cuando** se ejecute la migración, el sistema **deberá** hacerlo dentro de una única transacción (`BEGIN … COMMIT`), de modo que cualquier fallo de verificación deje la base en el estado anterior.

### R4 — Reversibilidad
**Cuando** se ejecute el plan de reversión, el sistema **deberá** restaurar la tabla legada con el nombre y los datos originales, y **deberá** verificar la igualdad contra la instantánea tomada antes de migrar.

### R5 — Instantánea de seguridad
**Antes** de renombrar el legado, el sistema **deberá** crear `control_lote_almacen_respaldo` con una copia íntegra de las filas.

### R6 — Preservación de DF2
**Mientras** existan datos migrados, el sistema **no deberá** permitir que un mismo responsable quede asociado a más de un depósito en `responsable_deposito` (PK del responsable).

### R7 — Integridad referencial
**Cuando** se creen las tablas nuevas, el sistema **deberá** declarar FK a `lote`, `deposito` y `usuario` con `ON UPDATE CASCADE ON DELETE RESTRICT`, siguiendo el estilo del proyecto.

### R8 — Desnormalización controlada
**Cuando** se consulte el top de categorías del día, el sistema **podrá** usar la vista materializada `mv_ventas_dia_categoria`; **deberá** refrescarse con `REFRESH MATERIALIZED VIEW CONCURRENTLY` y **deberá** auditarse contra la consulta base con doble `EXCEPT`.

## 3. Requisitos no funcionales

| ID | Requisito |
|---|---|
| NFR1 | La migración debe poder repetirse desde cero sin intervención manual. |
| NFR2 | El rollback debe ser idempotente y fallar con mensaje claro si no hay migración aplicada. |
| NFR3 | Toda la evidencia debe generarse sobre una base de prueba (`foodstore_u4`), nunca sobre `foodstore`. |
| NFR4 | Los scripts deben poder ejecutarse con `psql -v ON_ERROR_STOP=1`. |
| NFR5 | Ningún dato personal real debe enviarse a la IA; se usan datos ficticios del seed. |

## 4. Criterios de aceptación

1. `01_migrar_fnbc_transaccional.sql` termina con `COMMIT` y `NOTICE: Migración FNBC verificada`.
2. La vista devuelve 3 filas para la instancia de ejemplo.
3. `R1` tiene 2 filas y `R2` tiene 3 filas.
4. El doble `EXCEPT` devuelve 0 en ambos sentidos.
5. `02_rollback_fnbc.sql` restaura 3 filas y el doble `EXCEPT` contra la instantánea devuelve 0.
6. La vista materializada de desnormalización devuelve el mismo resultado que la consulta base.
