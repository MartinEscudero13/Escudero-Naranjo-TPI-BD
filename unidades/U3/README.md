# U3 — Índices, vistas y vistas materializadas

**Proyecto:** Food Store · **Equipo:** Escudero / Naranjo · **Motor:** PostgreSQL 16+ (probado en 18.6)

## Objetivo

Optimizar lecturas con índices parciales, encapsular consultas con vistas y resolver un reporte agregado con una vista materializada.

## Artefactos

| Artefacto | Ruta | Contenido |
|---|---|---|
| Índices | `TP_Unidad3_Semana5/ParteA/indices.sql` | 4 índices parciales `WHERE eliminado = FALSE` |
| Vistas | `TP_Unidad3_Semana5/ParteB/views.sql` | `v_productos_vigentes`, `v_pedidos_resumen`, `v_pedido_detalle` |
| Materializada | `TP_Unidad3_Semana5/ParteC/materializadas.sql` | `mv_ventas_dia_categoria` + índice único |
| Specs | `TP_Unidad3_Semana5/*/specs/` | Una spec por índice/vista, con verificación de equivalencia |
| Planes | `TP_Unidad3_Semana5/*/planes/` | `EXPLAIN (ANALYZE, BUFFERS)` antes/después |
| Informe | `TP_Unidad3_Semana5/informe_mediciones.md` | Mediciones y decisiones |
| DUIA | `TP_Unidad3_Semana5/duia.md` | Uso de IA |
| Copias base | `schema.sql`, `data.sql`, `objects.sql`, `queries.sql` | Base usada por los scripts de la unidad |

## Resultados principales

| Objeto | Antes | Después | Decisión |
|---|---:|---:|---|
| Q1 con índice parcial | 13,2 ms | 11,1 ms | Aceptado |
| Q2 | 0,3 ms | 0,6 ms | Descartado |
| Q3 | 367,9 ms | 296,5 ms | Descartado |
| Vista materializada de facturación | 330 ms | 0,1 ms | Aceptada |
| Equivalencia de vistas | — | 0 filas (doble `EXCEPT`) | Verificada |

## Reproducción

```powershell
# Desde unidades/U3/TP_Unidad3_Semana5
psql -d copia_trabajo -v ON_ERROR_STOP=1 -f ParteA/indices.sql
psql -d copia_trabajo -v ON_ERROR_STOP=1 -f ParteB/views.sql
psql -d copia_trabajo -v ON_ERROR_STOP=1 -f ParteC/materializadas.sql
```

Las rutas `../schema.sql` del README original siguen funcionando porque las copias base están en `unidades/U3/`.
