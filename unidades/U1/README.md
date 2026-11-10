# U1 — Integridad, transacciones y concurrencia

**Proyecto:** Food Store · **Equipo:** Escudero / Naranjo · **Motor:** PostgreSQL 16+ (probado en 18.6)

## Objetivo

Construir la base relacional del proyecto con integridad declarativa, borrado lógico, transacciones y control de concurrencia.

## Artefactos

| Artefacto | Ruta | Contenido |
|---|---|---|
| DDL | `sql/schema.sql` | ENUMs (`rol`, `estado_pedido`, `forma_pago`), 5 tablas, PK/FK/UNIQUE/CHECK, índices normales y parciales |
| Seed | `sql/data.sql` | Categorías, productos, usuarios y pedidos de ejemplo |
| Objetos | `sql/objects.sql` | 4 vistas, `calcular_total_pedido()`, 5 triggers y `sp_crear_pedido` |
| Consultas | `sql/queries.sql` | Una consulta por historia de usuario + 6 analíticas (A–F) |
| Transacciones | `sql/transacciones.sql` | Atomicidad, COMMIT/ROLLBACK, aislamiento y bloqueos (dos sesiones) |
| Concurrencia | `docs/informe_concurrencia.md` | Lectura no repetible, phantom reads y espera por bloqueo |
| Evidencia | `docs/evidencia_sesiones.md` | Transcripciones reales de las sesiones `psql` |
| Protocolo | `docs/protocolo_seguridad.md` | Copia, transacción y respaldo antes de ejecutar |
| DUIA | `docs/duia.md` | Uso de IA en reglas de negocio y triggers |

## Orden de ejecución

```bash
createdb foodstore
psql -d foodstore -f sql/schema.sql
psql -d foodstore -f sql/data.sql
psql -d foodstore -f sql/objects.sql
psql -d foodstore -f sql/queries.sql
```

`sql/transacciones.sql` **no** se corre de corrido: las secciones 3 y 4 requieren dos terminales `psql` simultáneas.

## Qué demuestra

- **Integridad:** PK/FK/UNIQUE/CHECK/NOT NULL, borrado lógico transversal y vistas `v_*_vigentes`.
- **Total materializado:** `pedido.total` se mantiene con triggers `AFTER STATEMENT` sobre `detalle_pedido`.
- **Concurrencia:** `sp_crear_pedido` usa `SELECT … FOR UPDATE` para evitar sobreventa.
- **Anomalías:** lectura no repetible y phantom reads se reproducen y se contrastan con `SERIALIZABLE`.
- **Bloqueos:** la sesión B espera hasta el `COMMIT` de A y luego falla por stock insuficiente; el stock nunca queda negativo.

## Evidencia

- `docs/evidencia_sesiones.md` — transcripciones literales.
- `docs/informe_concurrencia.md` — explicación verificada de cada escenario.
- `../entrega/primera-entrega/informe_tecnico.md` — informe de la primera entrega (U1–U3).
