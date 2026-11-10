# DUIA — Declaración de Uso de IA · TPI «Food Store» U1–U8

**Materia:** Base de Datos II — Tecnicatura Universitaria en Programación
**Trabajo:** TPI «Food Store» — entrega final (unidades 1 a 8)
**Equipo:** Martín Escudero y Lautaro Naranjo
**Herramientas declaradas:** OpenCode (agentes Plan y Build), Kiro (spec-driven), asistentes de la cátedra.

## 1. Alcance

La IA se usó como asistente de análisis, generación y revisión de SQL, scripts de administración, documentación y planes de prueba. **No se usó para tomar decisiones de negocio ni para inventar resultados**: todos los datos son ficticios o anonimizados, y toda salida se ejecutó sobre una copia, una transacción reversible o un entorno de laboratorio.

## 2. Uso por unidad

| Unidad | Herramienta | Para qué | Documento fuente |
|---|---|---|---|
| **U1** | OpenCode | Triggers de transición de estado, CHECK de fecha, validación de stock, explicación de anomalías de concurrencia | `unidades/U1/docs/duia.md` |
| **U2** | OpenCode / Kiro | Carga masiva, índices, reescrituras, lectura crítica de planes | `unidades/U2/semana3/duia.md`, `unidades/U2/semana4/duia_tp4.md` |
| **U3** | OpenCode | Índices parciales, vistas, vista materializada y specs | `unidades/U3/TP_Unidad3_Semana5/duia.md` |
| **U4** | OpenCode / Kiro | Dependencias funcionales, descomposición FNBC, migración transaccional y desnormalización | `unidades/U4/docs/duia_u4.md` |
| **U5** | OpenCode / Kiro | Matriz de roles, `SECURITY DEFINER`, auditoría, reconstrucción del incidente y anonimización | `unidades/U5/BITACORA.md`, `docs/kiro_roles_spec/` |
| **U6** | OpenCode | Scripts de respaldo/restauración, health check, mantenimiento y métricas | `unidades/U6/BITACORA.md` |
| **U7** | Asistente de la cátedra | Contraste de afirmaciones MongoDB vs. PostgreSQL | `unidades/U7/informe_u7.md` §C6, `evidencias/ia_consulta.txt` |
| **U8** | OpenCode / Kiro | Esquema SQLite, semáforo, casos C2–C6, code review final | `unidades/U8/food-store/docs/DUIA.md`, `bitacora_ia.md` |

## 3. Prompts representativos

1. **U1 — Reglas de negocio**
   > “Necesito un trigger BEFORE UPDATE en `pedido` que impida volver a PENDIENTE desde CONFIRMADO, TERMINADO o CANCELADO, con una lista blanca de transiciones y `RAISE EXCEPTION` con estado anterior e intentado.”

2. **U2 — Optimización**
   > “Con este plan real (`Parallel Seq Scan` sobre 400k detalles + `Hash Join` + `Sort` en disco), proponé índices o reescrituras justificando por nodo. Si no mejora, decilo y explicá por qué.”

3. **U4 — FNBC y migración**
   > “Dada R(LoteID, DepositoID, ResponsableControlID) con PK (LoteID, DepositoID) y DF2 ResponsableControlID→DepositoID: calculá clausuras, mostrá por qué no está en FNBC y proponé una descomposición sin pérdida. Después reescribí la migración dentro de BEGIN/COMMIT, con instantánea, doble EXCEPT y rollback.”

4. **U5 — Seguridad**
   > “Auditá `roles.sql` bajo mínimo privilegio y proponé mejoras. No asumas que `GRANT ALL` o `SUPERUSER` son aceptables: justificá cada permiso en una oración.”

5. **U6 — Mantenimiento**
   > “Escribí un `health_check.sql` con tamaño, conexiones, tuplas muertas, estadísticas y bloqueos, y un `maintenance.sql` que actúe solo si se cumple la regla. Nada de `VACUUM FULL`.”

6. **U8 — SQLite**
   > “Generá un esquema SQLite 3.37+ con tablas STRICT para una tablet offline: `producto_cache`, `pedido_borrador`, `item_borrador` y `cola_sync`. Precio en centavos, flags 0/1, FK activas, CHECK de forma de pago y estados. Sin usuarios ni contraseñas.”

7. **Code review final**
   > “Revisá todos los scripts de U1 a U8. Para cada hallazgo indicá archivo, problema, decisión (aceptado/corregido/descartado) y cómo comprobarlo en la base.”

## 4. Qué se aceptó y qué se descartó

| Propuesta de IA | Decisión | Motivo / verificación |
|---|---|---|
| `GRANT ALL` a roles de lectura y `SUPERUSER` a `admin_datos` “para simplificar” | **Rechazada** | Viola mínimo privilegio; contradecía la spec de Kiro. Se mantuvo la matriz puntual. |
| Migración FNBC en autocommit con `DROP … CASCADE` | **Rechazada** | Destructiva y no reversible. Se reescribió con transacción, instantánea y rollback. |
| Índices Q2/Q3/E2 | **Descartados** | Mismo plan o sin mejora medida (0,323 → 0,653 ms; 367,9 → 296,5 ms por caché). |
| Reincorporar el índice de Q2 | **Descartado con medición** | 0,323 → 0,653 ms, mismo `Nested Loop`. |
| Simulador completo en Python para U8 | **Descartado** | El enunciado permite SQL puro; el semáforo quedó en `semaforo.sql`. |
| `sp_crear_pedido_v2` con validación de duplicados | **Aceptado y probado** | Mensaje `El pedido tiene productos duplicados: 1`; conteos `5/9/350` estables. |
| Vista materializada `mv_ventas_dia_categoria` | **Aceptada con corrección** | 52,106 ms → 0,083 ms; se agregó índice único para `REFRESH CONCURRENTLY`. |
| Auditoría de la MV comparando solo `total_vendido` | **Rechazada** | No detectaba diferencias en `lineas`; se corrigió el `EXCEPT`. |
| Migrar todo el dominio a MongoDB | **Descartada** | PostgreSQL sigue siendo fuente de verdad; MongoDB como proyección de lectura. |
| Eliminar todos los índices parciales | **Descartada** | Solo el de `usuario.mail` era redundante; los de catálogo son útiles. |

## 5. Datos y privacidad

- No se enviaron a la IA contraseñas, mails ni datos personales reales.
- Los datos de la base son ficticios del seed de la cátedra.
- En U5 se usó `usuario_anon` (id sintético, hash sin mail real, fecha truncada al mes) y logs anonimizados.
- En U8, el CSV de la instantánea solo contiene catálogo, precio y stock; no contiene usuarios.
- Las credenciales de laboratorio de U5 están en `roles.sql` a propósito para reproducir las pruebas; no deben usarse en un entorno real.

## 6. Verificación

Cada script generado se leyó y se ejecutó antes de incorporarlo:

- **PostgreSQL:** `foodstore`, `copia_trabajo`, `foodstore_u4`, `foodstore_u5`, `foodstore_restore_test`.
- **SQLite:** `foodstore_movil.db` y `foodstore_movil_casos.db`.
- **MongoDB:** `foodstore_nosql` (5 pedidos, 10 líneas).
- **Evidencias:** carpetas `docs/evidencias/` de cada unidad y `unidades/U4/docs/evidencia_migracion_rollback.txt`.
- **Code review consolidado:** `entrega/CODE_REVIEW_U1-U8.md`.

## 7. Responsabilidad

El equipo leyó, ejecutó y comprendió cada salida antes de incorporarla. Las decisiones de diseño (prohibir `VACUUM FULL`, comparar métricas en vez de conteos a ojo, renombrar el legado, rechazar `SUPERUSER`, mantener PostgreSQL como fuente de verdad) son del equipo, no de la herramienta. Lo que no se pudo verificar en el entorno se declara como limitación en el informe técnico. En la defensa se explicará cada script y cada caso; lo que no se pueda explicar cuenta como no hecho.
