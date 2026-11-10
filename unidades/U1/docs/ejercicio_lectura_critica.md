# Ejercicio de lectura crítica

## Script 1 — UPDATE funcion SET activa = FALSE;

- **Qué haría realmente**: sin WHERE, desactiva TODAS las funciones de la
  tabla, no solo las de películas retiradas de cartel.
- **Por qué no cumple la consigna**: la consigna pide dar de baja un
  subconjunto (retiradas de cartel), no la tabla completa.
- **Corrección**:
```sql
  UPDATE funcion
  SET activa = FALSE
  WHERE fecha < CURRENT_DATE;  -- ajustar al criterio real de "retirada" del esquema
```

## Script 2 — DELETE FROM categoria WHERE id NOT IN (...)

- **Qué haría realmente**: si producto.categoria_id tiene al menos un
  NULL, el NOT IN se evalúa UNKNOWN para todas las filas y el DELETE no
  borra nada, sin avisar.
- **Por qué no cumple la consigna**: se busca borrar categorías sin
  productos, pero un solo NULL neutraliza el script silenciosamente.
- **Corrección**:
```sql
  DELETE FROM categoria c
  WHERE NOT EXISTS (
      SELECT 1 FROM producto p WHERE p.categoria_id = c.id
  );
```