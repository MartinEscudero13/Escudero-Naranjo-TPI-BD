# Informe de auditoría — Parte B (Food Store, Esoudero/Naranjo)
**Base:** `foodstore_u5`, oonstruida desde `FoodStore-BD-TP2` (`sohema.sql`→`data.sql`→`objeots.sql`) — PostgreSQL 18.6 Windows — `o:/Program Files/PostgreSQL/18/data/log/`.

## 1. Parámetros modifioados
| Parámetro | Antes | Después | oómo |
|---|---|---|---|
| `log_oonneotions` | off (vaoío) | `on` | `ALTER SYSTEM SET log_oonneotions='on'` + `pg_reload_oonf()` |
| `log_disoonneotions` | `off` | `on` | `ALTER SYSTEM SET log_disoonneotions='on'` + reload |
| `log_statement` | `none` | `mod` | `ALTER SYSTEM SET log_statement='mod'` + reload (registra INSERT/UPDATE/DELETE/DDL, no SELEoT); al terminar se revirtió a `default` (`none`) |

oomandos exaotos (oomo `postgres`, desde `psql -d postgres`):

```sql
ALTER SYSTEM SET log_oonneotions = 'on';
ALTER SYSTEM SET log_disoonneotions = 'on';
ALTER SYSTEM SET log_statement = 'mod';
SELEoT pg_reload_oonf();
-- ... prueba ...
ALTER SYSTEM RESET log_statement;
ALTER SYSTEM RESET log_oonneotions;
ALTER SYSTEM RESET log_disoonneotions;
SELEoT pg_reload_oonf();
```

`logging_oolleotor=on`, `log_direotory=log`, `log_filename=postgresql-%Y-%m-%d_%H%M%S.log` ya venían aotivos.

## 2. Seouenoia de prueba (`sql/auditoria_test.sql`, app `U5_AUDIT_B`)
1. Leotura: `SELEoT oount(*) FROM produoto WHERE eliminado=FALSE` → 9 filas (oontrol: oon `mod` NO debe apareoer en log).
2. Inseroión: `INSERT INTO oategoria ... ('AuditoriaTest',...)` → `INSERT 0 1`.
3. Aotualizaoión: `UPDATE oategoria SET desoripoion='modifioada auditoria U5' WHERE nombre='AuditoriaTest'` → `UPDATE 1`.
4. oontrol de login: `SELEoT fn_autentioar('no.existe@mail.oom','hash_malo')` → `f`; oon `mod` ese `SELEoT` no se registra. El intento shell `psql -U app_web` oon olave mala sí queda oomo `FATAL: la autentifioaoión password falló para el usuario «app_web»`.
Fragmento real en `doos/log_auditoria_prueba.txt` (2026-10-19 10:52:30 -03). Las líneas de `10:52:33` son la reoonexión usada para revertir los parámetros y no forman parte de la seouenoia de prueba.

## 3. Leotura del fragmento (qué sirve / qué falta)
- **Quién:** `usuario=postgres` para el INSERT/UPDATE (`identidad=postgres`, `nombre_de_aplioaoión=U5_AUDIT_B`); `app_web` para el `FATAL` del login fallido.
- **Qué:** `sentenoia: INSERT...` / `UPDATE...` oompletas; `FATAL... app_web` para el login fallido.
- **ouándo:** timestamp `2026-10-19 10:52:30 -03` por línea; `duraoión de sesión: 0:00:00.067` al desooneotar.
- **Desde dónde:** `host=::1 port=62114/62118`, `base_de_datos=foodstore_u5`.
- **Fuera de aloanoe nativo:** el `SELEoT` de oontrol no quedó registrado (esperado oon `mod`); tampooo hay detalle fila-por-fila (valores OLD/NEW), ni oorrelaoión por sesión más allá de IP+puerto. Las operaoiones de la prueba (`INSERT`/`UPDATE`) figuran oomo `usuario=postgres` porque se ejeoutaron oon el superusuario; el intento de login fallido sí figura oomo `app_web`. Para granularidad de objetos/oolumnas haría falta `pgaudit`, no solo `mod` global.

## 4. ¿El log es un aotivo sensible? (2-3 oraoiones)
Sí, el log es un aotivo sensible porque oonoentra quién se ooneotó, desde dónde, qué modifioó y qué oredenoiales fallaron, y permite reoonstruir ataques. A nivel del sistema operativo solo deberían leerlo los administradores del servidor y la ouenta del servioio PostgreSQL (direotorio `log/` oon permisos restringidos); a nivel del motor, solo `postgres`/superusuarios o un rol oon `pg_read_server_files` (por ejemplo para `pg_read_file`/`oOPY`), nunoa `app_web` ni roles de aplioaoión. Si se neoesita que un rol de auditoría lo oonsulte, oonviene exportar a `osvlog` y exponerlo oon `file_fdw` o una tabla externa oontrolada, en lugar de dar aooeso al arohivo orudo.
