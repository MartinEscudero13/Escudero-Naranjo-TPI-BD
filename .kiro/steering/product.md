# Food Store — Producto

Base de datos relacional para la gestión de pedidos de un negocio de comidas llamado **Food Store**. Proyecto académico (TPI de Base de Datos) desarrollado por Martín Escudero y Lautaro Naranjo.

## Alcance
Cubre cuatro épicas principales:
- **Categorías**: CRUD con baja lógica.
- **Productos**: CRUD con validación de categoría vigente y control de stock.
- **Usuarios**: CRUD con roles (`ADMIN` / `USUARIO`) y autenticación básica.
- **Pedidos y detalles**: creación transaccional con descuento de stock, estados y múltiples formas de pago.

## Restricciones importantes
- No hay frontend, API ni código de aplicación — toda la interacción es vía SQL.
- Ninguna baja hace `DELETE` físico; todas usan borrado lógico (`eliminado = TRUE`).
- Los nuevos pedidos siempre deben crearse a través de `sp_crear_pedido` para garantizar atomicidad y control de stock.
- El idioma del proyecto es **español**: comentarios, documentación, nombres de variables PL/pgSQL y mensajes de error deben estar en español.
