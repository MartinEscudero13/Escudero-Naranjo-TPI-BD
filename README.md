# Food Store — TPI Base de Datos II (U1 a U8)

**Martín Escudero y Lautaro Naranjo**

Repositorio consolidado del Trabajo Práctico Integrador «Food Store». Reúne la capa de datos completa:

**Repositorio:** https://github.com/MartinEscudero13/Escudero-Naranjo-TPI-BD

- **Relacional:** PostgreSQL 16+ (probado en 18.6).
- **Documental:** MongoDB 8.x.
- **Móvil:** SQLite 3.37+.

## Punto de entrada

| Documento | Contenido |
|---|---|
| [`entrega/README.md`](entrega/README.md) | Índice maestro de la entrega y mapa U1–U8. |
| [`entrega/CHECKLIST.md`](entrega/CHECKLIST.md) | Objetivo → artefacto → evidencia → estado. |
| [`INFORME_TECNICO_U1-U8.pdf`](INFORME_TECNICO_U1-U8.pdf) | Informe técnico final (5 puntos de la cátedra), en PDF. |
| [`entrega/DUIA_U1-U8.md`](entrega/DUIA_U1-U8.md) | Declaración consolidada de uso de IA. |

## Unidades

| Unidad | Carpeta | Contenido |
|---|---|---|
| U1 | [`unidades/U1`](unidades/U1/) | Integridad, transacciones y concurrencia |
| U2 | [`unidades/U2`](unidades/U2/) | Optimización (semana 3 y semana 4) |
| U3 | [`unidades/U3`](unidades/U3/) | Índices, vistas y vistas materializadas |
| U4 | [`unidades/U4`](unidades/U4/) | Normalización avanzada y desnormalización |
| U5 | [`unidades/U5`](unidades/U5/) | Administración y seguridad |
| U6 | [`unidades/U6`](unidades/U6/) | Mantenimiento, respaldo y recuperación |
| U7 | [`unidades/U7`](unidades/U7/) | NoSQL (MongoDB) |
| U8 | [`unidades/U8`](unidades/U8/) | SQLite, sincronización y code review |

## Orden de ejecución (relacional)

```bash
createdb foodstore
psql -d foodstore -f unidades/U1/sql/schema.sql
psql -d foodstore -f unidades/U1/sql/data.sql
psql -d foodstore -f unidades/U1/sql/objects.sql
psql -d foodstore -f unidades/U1/sql/queries.sql
```

`unidades/U1/sql/transacciones.sql` no se ejecuta de corrido: las secciones 3 y 4 requieren dos sesiones `psql` simultáneas.

## Estado

La entrega está consolidada y verificada contra [`entrega/CHECKLIST.md`](entrega/CHECKLIST.md). Las limitaciones conocidas están declaradas en el informe técnico y en el checklist.
