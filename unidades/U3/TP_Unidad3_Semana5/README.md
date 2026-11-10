# TP Unidad 3, Semana 5 — Índices, vistas y vistas materializadas

**Equipo:** Escudero / Naranjo

## Estructura (mapeo con la Sección 7 de la consigna)

| Consigna | Archivo |
|---|---|
| `schema.sql` (heredado) | `../schema.sql` |
| `data.sql` (heredado; volumen vía `../carga_masiva.sql`) | `../data.sql` |
| `queries.sql` (heredado) | `../queries.sql` |
| `ParteA/indices.sql` (Parte A) | `ParteA/indices.sql` |
| `ParteB/views.sql` (Parte B) + `ParteC/materializadas.sql` (Parte C, archivo aparte permitido) | `ParteB/views.sql`, `ParteC/materializadas.sql` |
| `specs/` | `ParteA/specs/` (3 índices + 1 descarte), `ParteB/specs/` (3 vistas), `ParteC/specs/` (1 materializada) |
| `planes/` | `ParteA/planes/`, `ParteB/planes/`, `ParteC/planes/` (scripts + evidencias) |
| `duia.md` | `duia.md` |
| `informe_mediciones.md` | `informe_mediciones.md` |
| `README.md` | este archivo |

## Protocolo de seguridad (cátedra)
1. Nunca sobre `foodstore`: `createdb -T foodstore copia_trabajo`
   (o rebuild `schema.sql`+`data.sql`+`objects.sql` + `carga_masiva.sql`).
2. Respaldo: `pg_dump copia_trabajo > respaldo_YYYYMMDD_HHMI.sql`.
3. Escrituras primero en transacción reversible (`BEGIN … ROLLBACK`).

## Reproducir las pruebas

```bash
# 0. Copia de trabajo con volumen (una vez)
createdb -T foodstore copia_trabajo
# (si hace falta: rebuild + psql -d copia_trabajo -f ../carga_masiva.sql)

# Parte A — antes
psql -d copia_trabajo -f ParteA/planes/medicion_qA.sql > ParteA/planes/qA_antes.txt
psql -d copia_trabajo -f ParteA/planes/medicion_qB.sql > ParteA/planes/qB_antes.txt
psql -d copia_trabajo -f ParteA/planes/medicion_qC.sql > ParteA/planes/qC_antes.txt
psql -d copia_trabajo -f ParteA/planes/medicion_qD.sql > ParteA/planes/qD_antes.txt
psql -d copia_trabajo -f ParteA/planes/medicion_escritura_run.sql   # ROLLBACK solo
# Parte A — crear y después
psql -d copia_trabajo -f ParteA/indices.sql
psql -d copia_trabajo -f ParteA/planes/medicion_qA.sql > ParteA/planes/qA_despues.txt
# ... idem qB/qC/qD + escritura_run.sql

# Parte B
psql -d copia_trabajo -f ParteB/views.sql
psql -d copia_trabajo -f ParteB/planes/verificacion_vistas.sql   # 0 filas esperado

# Parte C
psql -d copia_trabajo -f ParteC/materializadas.sql
psql -d copia_trabajo -c "SELECT * FROM mv_facturacion_categoria_mes ORDER BY mes, facturado DESC;"
psql -d copia_trabajo -c "REFRESH MATERIALIZED VIEW CONCURRENTLY mv_facturacion_categoria_mes;"
```

