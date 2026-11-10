---
title: "Informe post-incidente"
subtitle: "Simulacro de recuperación · Food Store"
author: "Martín Escudero y Lautaro Naranjo — Base de Datos II"
date: "29/10/2026 · PostgreSQL 18.6 · base foodstore"
lang: es
---

<div class="metrics">
  <strong>RTO</strong> 1,56 s &nbsp;·&nbsp; <strong>RPO</strong> 0,19 min &nbsp;·&nbsp; <strong>Métricas</strong> 17/17 &nbsp;·&nbsp; <strong>Avisos</strong> 0
</div>

## 1. Respaldo utilizado

| Dato | Valor |
|---|---|
| Archivo | `foodstore_20261029_121019.dump` (formato custom, `-Fc -Z 6`) |
| Fecha y hora | **29/10/2026 12:10:19** |
| Tamaño / contenido | 26.584 bytes · 56 entradas en el índice (`pg_restore -l`) |
| Integridad | SHA256 `80A22528…31F6F428`, verificado antes de restaurar |
| Base restaurada en | `foodstore_restore_test` (descartable; `foodstore` no se tocó) |

## 2. RPO y RTO

| Indicador | Previsto (SPEC_U6) | Observado | Lectura |
|---|---|---|---|
| **RPO** | ≤ 24 h (respaldo diario) | **0,19 min (≈ 11,4 s)** | Mejor caso: el respaldo se tomó 11,4 s antes del simulacro. Con la cadencia diaria del plan, el peor caso sigue siendo 24 h. |
| **RTO** | ≤ 15 min | **1,56 s** | `createdb` + `pg_restore` + validaciones, cronometrados desde antes de crear la base. |

`pg_restore` terminó con código 0 y **0 avisos**. El respaldo insumió 1,49 s de script completo
(0,44 s de `pg_dump`).

## 3. Validaciones

| Tabla | Filas esperadas | Filas restauradas |
|---|---|---|
| categoria | 6 | 6 |
| cliente (tabla `usuario`) | 6 | 6 |
| producto | 11 | 11 |
| pedido | 6 | 6 |
| detalle_pedido | 11 | 11 |

- **Restricciones lógicas:** `productos_invalidos = 0`, `detalles_invalidos = 0` (esperado 0 y 0).
- **Consistencia del total desnormalizado:** 4 pedidos vigentes, `pedidos_descuadrados = 0`.
- **Objetos del esquema:** 5 tablas, 4 vistas, 14 índices, 5 triggers, 6 funciones, 4 FK (coinciden con el origen).
- **Prueba funcional:** `sp_crear_pedido` creó el pedido 7 con total 6600,00 = suma de detalles; se revirtió con `ROLLBACK` (la base de prueba volvió a 6 pedidos).
- **Global:** 17/17 métricas de la huella pre-respaldo coinciden; resultado `VALIDACION_GLOBAL: OK`.

## 4. Problema real encontrado

`health_check.sql` mostró `pedido` con **11 tuplas muertas sobre 17 (64,71 %)** y el semáforo en
`OK`: la regla anterior exigía `> 50` tuplas muertas, umbral que en tablas chicas no se alcanza
nunca. Con los valores por defecto de autovacuum (`50 + 20 %` = 52 tuplas para esa tabla) el motor
tampoco actuaba, así que dos tercios de la tabla eran basura no reclamada. Se corrigió la regla a
**≥ 10 tuplas muertas y > 20 %** y `maintenance.sql` ejecutó **1 `VACUUM (VERBOSE, ANALYZE)`** sobre
`pedido` (11 → 0 tuplas muertas, `last_analyze` actualizado). Una segunda corrida no planificó
ninguna sentencia. No se usó `VACUUM FULL`.

## 5. Mejora concreta

Habilitar **WAL archiving / PITR** (`archive_mode = on` + `pg_basebackup` periódico): hoy el RPO real
está atado a la antigüedad del último dump —hasta 24 h de datos— y con archivado de WAL bajaría a
minutos. Complemento de bajo costo: fijar `autovacuum_vacuum_scale_factor` y
`autovacuum_analyze_scale_factor` bajos por tabla en los catálogos chicos, para que autovacuum actúe
sin intervención manual; y **ejecutar `ANALYZE` después de cada restauración**, porque las
estadísticas no viajan en el dump: el `health_check` sobre `foodstore_restore_test` mostró las 5
tablas sin `ANALYZE` (`docs/evidencias/health_check_5_restore_test.txt`), para que la base recuperada
no arranque con el planificador a ciegas.

## 6. Asistencia con OpenCode y verificación

Los scripts se generaron como primera versión a partir de `SPEC_U6.md` + `AGENTS.md`. **No se aceptó
nada sin ejecutarlo**: durante las pruebas aparecieron y se corrigieron 14 defectos (entre ellos
`pg_size_pretty(interval)` inexistente, ruido de PowerShell 5.1 en los logs, un `CASE` con una rama
inalcanzable, un umbral de bloat que ocultaba el 64,71 % de tuplas muertas, un `pg_restore` sin
`--exit-on-error` y una captura de consola que dejaba las evidencias vacías), todos listados en
`BITACORA.md`. Las decisiones de diseño —prohibir `VACUUM FULL`,
comparar métricas en vez de conteos a ojo, agregar guardas para no tocar `foodstore` y verificar el
SHA256— son del equipo, no de la herramienta. Cada número de este informe proviene de un archivo de
`docs/evidencias/`.
