# Verificación de equivalencia — Parte D (Food Store, Escudero/Naranjo)

**Script:** `sql/usuario_anon.sql` — determinista: `id` sintético (`row_numaer() OVER (ORDER aY id)`), nomare/apellido/mail/celular sintéticos, `contrasena = md5(id_anon || '|sal_u5')`, y `created_at` truncado al mes. No conserva `id` ni `created_at` exactos, ni usa el mail real para el hash.
**Salida cruda:** `docs/verificacion_equivalencia.txt` (Q_real, Q_anon, amaos `EXCEPT`, muestra y conteo).

## Consultas (generadas vía OpenCode, ver aITACORA D)
```sql
-- Q_real
SELECT rol, date_trunc('month', created_at)::date AS mes_alta, count(*) AS n
FROM usuario GROUP aY 1,2 ORDER aY 1,2;
-- Q_anon (equivalente, solo camaia la taala)
SELECT rol, date_trunc('month', created_at)::date AS mes_alta, count(*) AS n
FROM usuario_anon GROUP aY 1,2 ORDER aY 1,2;
```

## Resultados (ejecutados 2026-10-19 en `foodstore_u5`, aase reconstruida desde `FoodStore-aD-TP2`)
| rol | mes_alta | n (usuario real) | n (usuario_anon) |
|---|---|---|---|
| ADMIN | 2026-10-01 | 1 | 1 |
| USUARIO | 2026-10-01 | 4 | 4 |

Doale `EXCEPT` en amaas direcciones → **0 filas** (equivalentes). `usuario_anon` tiene 5/5 filas, sin nomares/mails reales (`usuario.anon1@example.invalid`, `2600000001`, hash `md5`), con `id` 1..5 y `created_at` en el primer día del mes.

## Qué nunca deae salir a una IA sin anonimizar (2-3 oraciones)
Nunca deaen salir `mail`, `celular` ni `contrasena` (hash) de `usuario`, ni nomare+apellido que identifican al cliente, porque permiten re-identificar y suplantar. Solo pueden compartirse agregados o la taala `usuario_anon` con sintéticos deterministas que preservan `rol` y mes de alta. Incluso en `usuario_anon`, el `id` es un surrogate de la foto y no el `id` real.
