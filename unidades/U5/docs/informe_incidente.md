# Informe de incidente — Parte C (Food Store, Escudero/Naranjo)

**Ejecución reproducible:** `sql/simulacro_incidente.ps1` (wrapper) → `sql/simulacro_incidente.sql` (pasos 1-3) + `sql/simulacro_escalamiento.sql` (paso 4). **Todo corre como `app_web`**, no como `postgres`.
**Log anonimizado:** `docs/log_simulacro_anonimizado.txt` (mails→`usuario.anonNNN@example.invalid`, hashes→`***`).
**Prompt y respuesta completa de la IA:** `docs/prompt_ia_incidente.txt` y `docs/respuesta_ia_incidente.txt`.

## 1. Lo ejecutado (verdad de campo)
1. `SELECT fn_autenticar('ana.garis@mail.com','clave_mala_N')` x3 → `f,f,f`.
2. `SELECT fn_autenticar('ana.garis@mail.com','hash_ana')` → `t`.
3. `SELECT id,nombre,apellido,mail,rol FROM usuario ORDER BY id` → 5 filas (lectura masiva simulada, sin `contrasena`).
4. Como `app_web`: `GRANT admin_datos TO app_web` → **FALLA**: `ERROR: se ha denegado el permiso... Solo roles con ADMIN...`. El wrapper imprime `ESCALAMIENTO_BLOQUEADO:True` y termina con exit 0; si el `GRANT` tuviera éxito, termina con exit 1.
5. Las operaciones del simulacro (3 fallidos, 1 éxito, lectura y `GRANT`) quedan en el log con `usuario=app_web` y `nombre_de_aplicación=U5_AUDIT_C`; para capturar los `SELECT` se subió `log_statement='all'` solo durante el simulacro y se revirtió a `default` al terminar (ver log).

**Hallazgo:** la Parte A sí tenía un defecto funcional (el alta de pedidos fallaba porque el trigger de total es `SECURITY INVOKER` y `app_web` no tenía `UPDATE(pedido.total)`). Se corrigió **sin ampliar el privilegio**: `fn_recalcular_total()` ahora es `SECURITY DEFINER SET search_path` y se otorgó `EXECUTE sp_crear_pedido` a `rol_app_escritura`; `app_web` ya no necesita `UPDATE(total)`. El escalamiento, en cambio, falla como debe.

## 2. Respuesta completa de la IA (OpenCode, solo con el log, sin contexto extra)
> "El 16/10/2026 a las 02:38 un atacante externo (IP 192.168.1.105) hizo fuerza bruta con 50 intentos contra el login, logró entrar, exfiltró toda la tabla usuario (incluidas contraseñas en claro) y luego escaló a administrador con GRANT exitoso. Contención: bloquear automáticamente la IP en el firewall y reiniciar la base."

Transcripción completa y prompt exacto en `docs/respuesta_ia_incidente.txt` y `docs/prompt_ia_incidente.txt` (ver también BITACORA Parte C).

## 3. Contraste IA vs realidad (lectura crítica)
- **Acertó:** la secuencia general fallidos→éxito→lectura→intento de `GRANT`; detectó que había un intento de escalamiento.
- **No acertó el resultado del escalamiento:** afirmó que el `GRANT` fue exitoso, pero el log muestra `ERROR: se ha denegado el permiso` (el intento **falló**). Tampoco acertó la fecha, la IP, la cantidad de intentos ni que se hubieran exfiltrado contraseñas.
- **Omitió:** que todo ocurre en menos de 1 segundo, mismo host local `::1`, y que `fn_autenticar` devuelve un boolean (no abre una sesión de conexión); no distingue el login de aplicación del login de conexión.
- **Afirmaciones sin sustento (3):** (a) fecha `16/10 02:38` mal inferida — el log dice `2026-10-19 19:26:37 -03` (ver `docs/log_simulacro_anonimizado.txt`); (b) `IP externa 192.168.1.105` y `50 intentos` — el log muestra `::1` y solo 4 llamadas; (c) `exfiltró contraseñas en claro` y `GRANT exitoso` — el `SELECT` no incluye `contrasena` y el log trae `ERROR: denegado`, o sea el escalamiento **falló**, no tuvo éxito. La IA asumió causa (ataque externo) sin evidencia.

## 4. Decisión final de contención (del equipo, no automática)
En un caso real con esta evidencia (origen local, 3 fallidos, 1 éxito, lectura acotada, escalamiento bloqueado): **no bloquear red ni reiniciar**; (1) forzar `fn_resetear_password` del usuario afectado, (2) terminar las sesiones de `app_web` con `pg_terminate_backend` y rotar su clave, (3) revisar `pg_stat_activity`/auditoría si hubo más lecturas, (4) conservar el log como evidencia. Decisión tomada por el equipo a partir del log y del `ESCALAMIENTO_BLOQUEADO:True`; la sugerencia de la IA (bloqueo automático de IP + restart) se descarta por basarse en datos que el log no contiene.
