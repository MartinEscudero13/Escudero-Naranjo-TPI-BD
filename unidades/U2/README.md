# U2 — Optimización de consultas

**Proyecto:** Food Store · **Equipo:** Escudero / Naranjo · **Motor:** PostgreSQL 16+ (probado en 18.6)

La unidad se trabajó en dos semanas. Los artefactos están separados en `semana3/` y `semana4/`.

## Semana 3 — Índices, planes y lectura crítica

| Artefacto | Ruta | Contenido |
|---|---|---|
| Carga masiva | `semana3/carga_masiva.sql` | 50k productos, 20k usuarios, 200k pedidos y 400k detalles |
| Optimización | `semana3/optimizacion_parte2.sql` | Q1/Q2/Q3/QB antes y después |
| Competencia | `semana3/q5_competencia.sql` | Tres estrategias de índice para Q5 |
| Consultas | `semana3/parte4_consultas.sql` | Specs y verificación de equivalencia |
| Planes | `semana3/planes/` | `EXPLAIN (ANALYZE, BUFFERS)` antes/después |
| Informe | `semana3/informe_semana3.md` | Mediciones y decisiones |
| Prompt/respuesta Kiro | `semana3/prompt_kiro_parte3.txt`, `respuesta_kiro_parte3.txt` | Lectura crítica del plan Q5-E1 |
| DUIA | `semana3/duia.md` | Uso de IA en la optimización |

## Semana 4 — Reportes analíticos asistidos por IA

| Artefacto | Ruta | Contenido |
|---|---|---|
| Laboratorio | `semana4/parte1_laboratorio.sql` | Consultas QB/QC lentas sobre `copia_trabajo` |
| Consultas | `semana4/parte3_consultas.sql` | Ranking con ventana y subconsulta correlacionada |
| Verificación | `semana4/parte3_verificacion.sql` | Doble `EXCEPT` de equivalencia |
| Competencia | `semana4/parte4_competencia.sql` | Índices propuestos y descartados |
| Planes | `semana4/planes/` | Planes QB/QC antes y después |
| Informe | `semana4/informe_semana4.docx` | Informe de la semana |
| Prompt/respuesta IA | `semana4/prompt_tp4_parte2.txt`, `respuesta_ia_parte2.txt` | Contraste de la explicación del plan |
| DUIA | `semana4/duia_tp4.md` | Uso de IA en la semana 4 |

## Resultados principales

| Consulta | Antes | Después | Decisión |
|---|---:|---:|---|
| Q1 — productos cat. 2 + precio | 13,221 ms | 11,071 ms | Índice parcial aceptado |
| Q2 — historial usuario 42 | 0,323 ms | 0,653 ms | Descartado (mismo plan) |
| Q3 — top 5 vendidos | 367,893 ms | 296,487 ms | Descartado (caché) |
| QB — facturación por mes | 620,769 ms | 715,709 ms | Sin mejora |
| Q5-E1 — competencia | 15,272 ms | ~10,2 ms (1,5x) | Ganador conservado |
| Q5-E2 — covering | — | planner la ignoró | Descartado |

## Reproducción

```powershell
# Copia de trabajo con volumen
createdb -T foodstore copia_trabajo
psql -d copia_trabajo -v ON_ERROR_STOP=1 -f semana3/carga_masiva.sql
psql -d copia_trabajo -v ON_ERROR_STOP=1 -f semana3/optimizacion_parte2.sql
```

> `carga_masiva.sql` aborta si no se ejecuta sobre `copia_trabajo`.

## Nota de consolidación

Las versiones canónicas de `carga_masiva.sql`, `optimizacion_parte2.sql`, `parte4_consultas.sql`, `q5_competencia.sql`, `informe_semana3.md` y `prompt_kiro_parte3.txt` son las que estaban en la raíz del repo (incluyen correcciones posteriores). Reemplazaron a las copias de la carpeta original del TP.
