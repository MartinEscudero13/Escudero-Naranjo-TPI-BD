# Food Store — TP8 · La base de la tablet y el cierre de la capa de datos

**Base de Datos II — Unidad 8 · Trabajo Práctico N.º 8**  
**Equipo:** Martín Escudero y Lautaro Naranjo  
**Entorno probado:** PostgreSQL 18.6 · SQLite 3.54.1 · Windows 11 / PowerShell 5.1

Este trabajo cierra la capa de datos del proyecto Food Store. La tablet del
food truck trabaja **sin señal**: guarda una copia de lectura del catálogo,
arma borradores de pedido y los deja en una cola. Cuando vuelve la conexión,
un **semáforo** compara cada borrador contra la última instantánea del
servidor y decide si se rechaza, si hay un conflicto de precio o si se puede
simular la aprobación.

> **Regla de oro:** el móvil propone, el servidor dispone.  
> `SIMULADO_APROBADO` **no es una venta**. El precio, el stock y la venta
> los decide PostgreSQL. La tablet nunca modifica el stock ni el precio del
> servidor.

---

## 1. Estructura del entregable

```text
food-store/
├── README.md
├── movil/
│   ├── schema_sqlite.sql              consigna 1.b
│   ├── pruebas_sqlite.sql             consigna 1.c
│   ├── semaforo.sql                   consigna 2.b
│   ├── importar_snapshot.sql          importación del CSV (2.a)
│   ├── recargar_catalogo.sql          carga/recarga de producto_cache
│   ├── servidor_snapshot.csv          instantánea inicial (2.a)
│   ├── foodstore_movil.db             base SQLite entregada (1.c + semáforo base)
│   └── casos/
│       ├── C2_borrador.sql
│       ├── C2_aceptar_precio.sql
│       ├── C3_stock_insuficiente.sql
│       ├── C4_borrador.sql
│       ├── C5_sin_cambios.sql
│       ├── C6_reenvio.sql
│       ├── snapshots/
│       │   ├── snapshot_inicial.csv
│       │   ├── snapshot_c2.csv
│       │   └── snapshot_c4.csv
│       └── foodstore_movil_casos.db   copia de trabajo con C2–C6
├── servidor/
│   ├── v_snapshot_movil.sql           vista de la instantánea (2.a)
│   ├── exportar_snapshot.sql          \copy de psql
│   ├── verificar_sin_cambios.sql      control de que la tablet no escribió
│   ├── casos/
│   │   ├── C2_subir_precio.sql
│   │   └── C4_baja_logica.sql
│   └── mejoras/
│       ├── sp_crear_pedido_v2.sql     hallazgo 1/5 del code review
│       └── ix_usuario_mail_vigente_drop.sql  hallazgo 3
└── docs/
    ├── informe.pdf                    informe final (máx. 6 páginas)
    ├── informe.md                     fuente del informe
    ├── code_review.md                 tabla completa de hallazgos
    ├── bitacora_ia.md                 bitácora de uso de IA
    ├── DUIA.md                        Declaración de Uso de IA
    ├── defensa.md                     guion del ensayo de 10 minutos
    ├── kiro/
    │   ├── requirements.md
    │   ├── design.md
    │   └── tasks.md
    └── evidencias/
        ├── pruebas_sqlite.txt
        ├── casos_c2_c6.txt
        └── code_review.txt
```

---

## 2. Requisitos

- PostgreSQL 16 o superior, con `psql` y `createdb` en el `PATH`.
- SQLite **3.37 o superior** (las tablas usan `STRICT`).
- `sqlite3` en el `PATH`. En Windows se puede instalar con:
  ```powershell
  winget install --id SQLite.SQLite -e
  ```
- No se necesita Python, frontend ni API. Todo se resuelve con SQL.

> **Importante:** trabajá sobre una base de **pruebas** (`foodstore_tp8`),
> nunca sobre la base de producción. No hay contraseñas, mails ni datos
> personales reales en SQLite ni en los prompts a la IA.

---

## 3. Crear todo desde cero

### 3.1. PostgreSQL de pruebas y vista de instantánea

Desde la raíz del repositorio del proyecto (la base relacional canónica está
en `unidades/U1/sql/`):

```bash
createdb foodstore_tp8

psql -d foodstore_tp8 -f unidades/U1/sql/schema.sql
psql -d foodstore_tp8 -f unidades/U1/sql/data.sql
psql -d foodstore_tp8 -f unidades/U1/sql/objects.sql
psql -d foodstore_tp8 -f unidades/U8/food-store/servidor/v_snapshot_movil.sql
```

La vista `v_snapshot_movil` devuelve **todos** los productos, incluso los
eliminados y los no disponibles. Eso es deliberado: el semáforo necesita
distinguir “no existe” de “existe pero fue dado de baja”.

### 3.2. Exportar la instantánea a CSV

Desde `food-store/movil/`:

```bash
psql -d foodstore_tp8 -f ../servidor/exportar_snapshot.sql
```

El comando real que ejecuta `psql` es:

```sql
\copy (SELECT * FROM v_snapshot_movil ORDER BY producto_id) TO 'servidor_snapshot.csv' CSV HEADER
```

En el CSV los booleanos salen como `t`/`f`. La tabla `snapshot_servidor`
los guarda como `TEXT` y `recargar_catalogo.sql` los convierte a `0/1`.
**No se edita el CSV a mano.**

### 3.3. Crear la base SQLite y cargar el catálogo

Desde `food-store/movil/`:

```bash
sqlite3 foodstore_movil.db < schema_sqlite.sql
sqlite3 foodstore_movil.db < importar_snapshot.sql
sqlite3 foodstore_movil.db < recargar_catalogo.sql
```

`schema_sqlite.sql` activa `PRAGMA foreign_keys = ON;` y crea las cuatro
tablas `STRICT` (`producto_cache`, `pedido_borrador`, `item_borrador`,
`cola_sync`) más la tabla de staging `snapshot_servidor`.
`importar_snapshot.sql` usa `.import --csv --skip 1` y `recargar_catalogo.sql`
hace un UPSERT: las filas que desaparecen del servidor **no se borran**,
se marcan `eliminado = 1`.

### 3.4. Probar la base de la tablet (consigna 1.c)

```bash
sqlite3 -header -column foodstore_movil.db < pruebas_sqlite.sql
```

La prueba muestra:

1. Un borrador completo con `BEGIN … COMMIT`.
2. La misma operación deshecha con `ROLLBACK`.
3. **C1:** la consulta del catálogo disponible funciona sin PostgreSQL.
4. **C7:** cantidad `0` y producto inexistente fallan por `CHECK` y `FOREIGN KEY`;
   no queda ninguna fila nueva.

El script termina con código 1 porque los dos errores de C7 son
**esperados**. La evidencia completa está en `docs/evidencias/pruebas_sqlite.txt`.

### 3.5. Correr el semáforo (consigna 2.b)

```bash
sqlite3 -header -column foodstore_movil.db < semaforo.sql
```

El semáforo solo evalúa filas con `estado = 'PENDIENTE'`:

| Color | Estado | Regla |
|---|---|---|
| Rojo | `RECHAZADO` | producto inexistente, dado de baja, no disponible o stock insuficiente |
| Amarillo | `CONFLICTO` | no hay rojo, pero cambió algún precio |
| Verde | `SIMULADO_APROBADO` | todo coincide con la instantánea |

Si se vuelve a ejecutar sin nuevas solicitudes, `changes()` devuelve `0`:
la simulación es idempotente. La base entregada
(`foodstore_movil.db`) ya tiene el borrador de prueba y su resultado verde.

### 3.6. Reproducir los casos C2 a C6

Los casos se corren sobre una **copia** (`casos/foodstore_movil_casos.db`)
para no alterar la base entregada. El procedimiento es siempre el mismo:

1. Preparar el borrador con el script `casos/Cx_*.sql`.
2. Preparar el servidor con el script `servidor/casos/Cx_*.sql` (solo C2 y C4).
3. Exportar una instantánea nueva a `casos/snapshots/snapshot_cx.csv`.
4. Copiarla a `servidor_snapshot.csv` e importarla:
   ```bash
   cp casos/snapshots/snapshot_c2.csv servidor_snapshot.csv   # Linux/macOS
   Copy-Item casos/snapshots/snapshot_c2.csv servidor_snapshot.csv  # PowerShell
   sqlite3 casos/foodstore_movil_casos.db < importar_snapshot.sql
   sqlite3 casos/foodstore_movil_casos.db < recargar_catalogo.sql
   ```
5. Correr `semaforo.sql` y anotar el resultado.

| Caso | Preparación | Resultado esperado |
|---|---|---|
| C2 | borrador de Fugazzeta a 350000; el servidor sube a 390000 | `CONFLICTO`; al aceptar el cliente (390000 + UUID nuevo) → `SIMULADO_APROBADO` |
| C3 | Napolitana: stock 10, cantidad 11 | `RECHAZADO` por stock |
| C4 | borrador de Jamón y queso; el servidor lo da de baja lógica | `RECHAZADO`; al recargar el catálogo la fila queda con `eliminado = 1` pero no aparece en `v_catalogo_disponible` |
| C5 | borrador sin cambios | `SIMULADO_APROBADO` |
| C6 | reenviar el mismo `solicitud_uuid` | error de PK; repetir el semáforo no reevalúa (`changes() = 0`) |

La salida completa de los cinco casos está en
`docs/evidencias/casos_c2_c6.txt`.

### 3.7. Verificar que PostgreSQL no cambió

Antes de los casos y después del último semáforo:

```bash
psql -d foodstore_tp8 -f ../servidor/verificar_sin_cambios.sql
```

Los valores deben ser idénticos:

```text
pedidos | detalles | stock_total | total_vigente | ultimo_pedido_id
      5 |        9 |         350 |      33300.00 |               5
```

Los cambios de precio (C2) y la baja lógica (C4) son preparaciones
deliberadas del servidor; no alteran el conteo de pedidos ni el stock.

---

## 4. Decisiones de diseño

- **Precio en centavos:** `precio_centavos INTEGER` evita errores de
  punto flotante en SQLite. El servidor exporta `(precio * 100)::BIGINT`.
- **`STRICT` + `CHECK`:** SQLite no tiene `ENUM`; los estados y formas de
  pago se validan con `CHECK`. Las claves foráneas se activan en cada
  conexión con `PRAGMA foreign_keys = ON;`.
- **Baja lógica también en la tablet:** `producto_cache` nunca borra filas;
  marca `eliminado = 1`. Así un borrador viejo no queda huérfano y el
  semáforo puede reportar “dado de baja”.
- **Idempotencia:** `cola_sync.solicitud_uuid` es la clave primaria. El
  semáforo solo toca `PENDIENTE`. Reenviar el mismo UUID falla y repetir la
  simulación no reevalúa.
- **Fechas:** las marcas de tiempo de SQLite usan `datetime('now')`, que
  devuelve UTC. La fecha de la instantánea es la del servidor
  (`CURRENT_DATE`) y viaja en el CSV.
- **La tablet no confirma ventas:** `SIMULADO_APROBADO` es un veredicto
  local. El servidor debe volver a validar stock, precio y usuario antes de
  crear el pedido real.

---

## 5. Code review con IA

La revisión completa está en `docs/code_review.md` y la salida de las
pruebas en `docs/evidencias/code_review.txt`. Se revisaron scripts de las
unidades 1, 2, 3 y 5. Hallazgos principales:

| # | Unidad | Hallazgo | Decisión |
|---|---|---|---|
| 1 | U1/U2 | `sp_crear_pedido` no valida productos duplicados en el JSON | Corregido en `sp_crear_pedido_v2.sql` |
| 2 | U2 | El pedido 5 de `data.sql` tiene `total = 700` y ninguna línea vigente | Aceptado y documentado |
| 3 | U3 | `ix_usuario_mail_vigente` es redundante con `UNIQUE(mail)` | Corregido en copia (drop + plan) |
| 4 | U3 | El índice de Q2 no mejora y se descartó | Descartado con medición |
| 5 | U5 | Las contraseñas de seed no son hashes reales | Aceptado; fuera de alcance |
| 6 | U1/U2 | `queries.sql` mezcla DML y SELECT y no es idempotente | Descartado con fundamento |

---

## 6. Kiro, bitácora y defensa

- `docs/kiro/requirements.md`: cuatro requisitos EARS, cada uno ligado a un caso.
- `docs/kiro/design.md`: diseño de las tablas, el semáforo y la idempotencia.
- `docs/kiro/tasks.md`: tareas de generación y verificación.
- `docs/bitacora_ia.md`: al menos tres entradas con lo aceptado y lo descartado.
- `docs/DUIA.md`: Declaración de Uso de IA de la cátedra.
- `docs/defensa.md`: guion de 10 minutos (mapa, caso en vivo, hallazgo de IA).
- `docs/build_pdf.ps1`: regenera `docs/informe.pdf` desde `informe.md`
  (requiere `pandoc` y Chrome o Edge).

---

## 7. Reglas que no se negocian

1. Se trabaja sobre una copia de la base, con datos inventados.
2. No hay contraseñas, mails ni datos personales reales en SQLite ni en
   los prompts a la IA.
3. La tablet nunca cambia el stock ni el precio del servidor ni confirma
   ventas: `SIMULADO_APROBADO` no es una venta.
4. Todo lo generado con IA se leyó y se probó antes de ejecutarlo. Lo que
   no se pueda explicar en la defensa cuenta como no hecho.
