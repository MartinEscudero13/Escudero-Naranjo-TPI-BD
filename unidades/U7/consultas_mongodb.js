// TP Unidad 7 — Food Store
// Escudero Martín y Naranjo Lautaro
//
// mongosh "mongodb://127.0.0.1:27017/foodstore_nosql?directConnection=true" --file consultas_mongodb.js

use("foodstore_nosql");

// Se recrea en cada corrida para poder repetir la prueba.
db.pedidos.drop();

db.createCollection("pedidos", {
  validator: {
    $and: [
      {
        $jsonSchema: {
          bsonType: "object",
          required: [
            "pedido_id",
            "fecha",
            "estado",
            "forma_pago",
            "total",
            "eliminado",
            "cliente",
            "lineas",
          ],
          properties: {
            pedido_id: { bsonType: "int" },
            fecha: { bsonType: "date" },
            estado: {
              enum: ["PENDIENTE", "CONFIRMADO", "TERMINADO", "CANCELADO"],
            },
            forma_pago: { enum: ["EFECTIVO", "TARJETA", "TRANSFERENCIA"] },
            total: { bsonType: "decimal" },
            eliminado: { bsonType: "bool" },
            cliente: {
              bsonType: "object",
              required: ["usuario_id", "nombre", "apellido", "mail"],
              properties: {
                usuario_id: { bsonType: "int" },
                nombre: { bsonType: "string" },
                apellido: { bsonType: "string" },
                mail: { bsonType: "string" },
              },
            },
            lineas: {
              bsonType: "array",
              minItems: 1,
              items: {
                bsonType: "object",
                required: [
                  "detalle_id",
                  "producto_id",
                  "nombre_producto",
                  "cantidad",
                  "precio_unitario",
                  "subtotal",
                  "eliminado",
                ],
                properties: {
                  detalle_id: { bsonType: "int" },
                  producto_id: { bsonType: "int" },
                  nombre_producto: { bsonType: "string" },
                  cantidad: { bsonType: "int" },
                  precio_unitario: { bsonType: "decimal" },
                  subtotal: { bsonType: "decimal" },
                  eliminado: { bsonType: "bool" },
                },
              },
            },
          },
        },
      },
      // total = suma de los subtotales de líneas activas
      {
        $expr: {
          $eq: [
            "$total",
            {
              $sum: {
                $map: {
                  input: {
                    $filter: {
                      input: "$lineas",
                      as: "l",
                      cond: { $eq: ["$$l.eliminado", false] },
                    },
                  },
                  as: "l",
                  in: "$$l.subtotal",
                },
              },
            },
          ],
        },
      },
    ],
  },
  validationLevel: "strict",
  validationAction: "error",
});

// Un pedido y un detalle no se pueden repetir.
db.pedidos.createIndex({ pedido_id: 1 }, { unique: true });
db.pedidos.createIndex({ "lineas.detalle_id": 1 }, { unique: true });

// Índices para las consultas de más abajo.
db.pedidos.createIndex({ estado: 1, eliminado: 1 });
db.pedidos.createIndex({ "lineas.producto_id": 1, "lineas.eliminado": 1 });
db.pedidos.createIndex({ total: 1 });

// Pedidos 1, 2, 3, 4 y 6. El 5 queda afuera porque su total (700.00) no
// cuadra con la suma de líneas activas (0.00): la baja se aplicó antes de
// los triggers. Al final se prueba que el validador lo rechaza.

const migracion = db.pedidos.insertMany([
  {
    pedido_id: NumberInt(1),
    fecha: ISODate("2026-06-01T00:00:00.000Z"),
    estado: "TERMINADO",
    forma_pago: "EFECTIVO",
    total: NumberDecimal("8500.00"),
    eliminado: false,
    cliente: {
      usuario_id: NumberInt(2),
      nombre: "Juan",
      apellido: "Pérez",
      mail: "juan.perez@mail.com",
    },
    lineas: [
      {
        detalle_id: NumberInt(1),
        producto_id: NumberInt(1),
        nombre_producto: "Muzzarella",
        cantidad: NumberInt(2),
        precio_unitario: NumberDecimal("3200.00"),
        subtotal: NumberDecimal("6400.00"),
        eliminado: false,
      },
      {
        detalle_id: NumberInt(2),
        producto_id: NumberInt(4),
        nombre_producto: "Carne",
        cantidad: NumberInt(3),
        precio_unitario: NumberDecimal("700.00"),
        subtotal: NumberDecimal("2100.00"),
        eliminado: false,
      },
    ],
  },
  {
    pedido_id: NumberInt(2),
    fecha: ISODate("2026-06-05T00:00:00.000Z"),
    estado: "CONFIRMADO",
    forma_pago: "TARJETA",
    total: NumberDecimal("5300.00"),
    eliminado: false,
    cliente: {
      usuario_id: NumberInt(3),
      nombre: "María",
      apellido: "López",
      mail: "maria.lopez@mail.com",
    },
    lineas: [
      {
        detalle_id: NumberInt(3),
        producto_id: NumberInt(2),
        nombre_producto: "Fugazzeta",
        cantidad: NumberInt(1),
        precio_unitario: NumberDecimal("3500.00"),
        subtotal: NumberDecimal("3500.00"),
        eliminado: false,
      },
      {
        detalle_id: NumberInt(4),
        producto_id: NumberInt(7),
        nombre_producto: "Coca-Cola 1.5L",
        cantidad: NumberInt(1),
        precio_unitario: NumberDecimal("1800.00"),
        subtotal: NumberDecimal("1800.00"),
        eliminado: false,
      },
    ],
  },
  {
    pedido_id: NumberInt(3),
    fecha: ISODate("2026-07-10T00:00:00.000Z"),
    estado: "CONFIRMADO",
    forma_pago: "TARJETA",
    total: NumberDecimal("0.00"),
    eliminado: true,
    cliente: {
      usuario_id: NumberInt(4),
      nombre: "Carlos",
      apellido: "Fernández",
      mail: "carlos.fdz@mail.com",
    },
    lineas: [
      {
        detalle_id: NumberInt(5),
        producto_id: NumberInt(5),
        nombre_producto: "Jamón y queso",
        cantidad: NumberInt(6),
        precio_unitario: NumberDecimal("650.00"),
        subtotal: NumberDecimal("3900.00"),
        eliminado: true,
      },
      {
        detalle_id: NumberInt(6),
        producto_id: NumberInt(9),
        nombre_producto: "Flan casero",
        cantidad: NumberInt(1),
        precio_unitario: NumberDecimal("1200.00"),
        subtotal: NumberDecimal("1200.00"),
        eliminado: true,
      },
    ],
  },
  {
    pedido_id: NumberInt(4),
    fecha: ISODate("2026-07-15T00:00:00.000Z"),
    estado: "TERMINADO",
    forma_pago: "EFECTIVO",
    total: NumberDecimal("14400.00"),
    eliminado: false,
    cliente: {
      usuario_id: NumberInt(2),
      nombre: "Juan",
      apellido: "Pérez",
      mail: "juan.perez@mail.com",
    },
    lineas: [
      {
        detalle_id: NumberInt(7),
        producto_id: NumberInt(3),
        nombre_producto: "Napolitana",
        cantidad: NumberInt(3),
        precio_unitario: NumberDecimal("3600.00"),
        subtotal: NumberDecimal("10800.00"),
        eliminado: false,
      },
      {
        detalle_id: NumberInt(8),
        producto_id: NumberInt(7),
        nombre_producto: "Coca-Cola 1.5L",
        cantidad: NumberInt(2),
        precio_unitario: NumberDecimal("1800.00"),
        subtotal: NumberDecimal("3600.00"),
        eliminado: false,
      },
    ],
  },
  {
    pedido_id: NumberInt(6),
    fecha: ISODate("2026-09-22T00:00:00.000Z"),
    estado: "PENDIENTE",
    forma_pago: "EFECTIVO",
    total: NumberDecimal("8400.00"),
    eliminado: false,
    cliente: {
      usuario_id: NumberInt(2),
      nombre: "Juan",
      apellido: "Pérez",
      mail: "juan.perez@mail.com",
    },
    lineas: [
      {
        detalle_id: NumberInt(10),
        producto_id: NumberInt(1),
        nombre_producto: "Muzzarella",
        cantidad: NumberInt(2),
        precio_unitario: NumberDecimal("3300.00"),
        subtotal: NumberDecimal("6600.00"),
        eliminado: false,
      },
      {
        detalle_id: NumberInt(11),
        producto_id: NumberInt(7),
        nombre_producto: "Coca-Cola 1.5L",
        cantidad: NumberInt(1),
        precio_unitario: NumberDecimal("1800.00"),
        subtotal: NumberDecimal("1800.00"),
        eliminado: false,
      },
    ],
  },
]);

print("\n== Resultado del insertMany ==");
printjson({
  acknowledged: migracion.acknowledged,
  insertedIds: migracion.insertedIds,
});
print("countDocuments(): " + db.pedidos.countDocuments());

print("\n== Cantidad de líneas migradas ==");
printjson(
  db.pedidos
    .aggregate([{ $unwind: "$lineas" }, { $count: "lineas" }])
    .toArray(),
);

// Consultas a) a d).

print("\n== a) Todos los pedidos (id y estado) ==");
printjson(
  db.pedidos
    .find({}, { pedido_id: 1, estado: 1, eliminado: 1, _id: 0 })
    .sort({ pedido_id: 1 })
    .toArray(),
);

print("\n== b) Pedidos en estado TERMINADO (activos) ==");
printjson(
  db.pedidos
    .find(
      { estado: "TERMINADO", eliminado: false },
      { pedido_id: 1, estado: 1, total: 1, _id: 0 },
    )
    .sort({ pedido_id: 1 })
    .toArray(),
);

print(
  "\n== c) Pedidos activos con el producto Coca-Cola 1.5L (producto_id 7) ==",
);
printjson(
  db.pedidos
    .find(
      {
        eliminado: false,
        lineas: {
          $elemMatch: { producto_id: NumberInt(7), eliminado: false },
        },
      },
      { pedido_id: 1, estado: 1, _id: 0 },
    )
    .sort({ pedido_id: 1 })
    .toArray(),
);

print("\n== d) Pedidos activos con total > 8000.00 ==");
printjson(
  db.pedidos
    .find(
      { total: { $gt: NumberDecimal("8000.00") }, eliminado: false },
      { pedido_id: 1, total: 1, estado: 1, _id: 0 },
    )
    .sort({ pedido_id: 1 })
    .toArray(),
);

print("\n== Documento completo de ejemplo (pedido 1) ==");
printjson(db.pedidos.findOne({ pedido_id: NumberInt(1) }));

// Prueba negativa: el pedido 5 tiene total 700.00 con la línea eliminada.

print("\n== Prueba negativa: pedido 5 inconsistente ==");
try {
  db.pedidos.insertOne({
    pedido_id: NumberInt(5),
    fecha: ISODate("2026-07-18T00:00:00.000Z"),
    estado: "CANCELADO",
    forma_pago: "EFECTIVO",
    total: NumberDecimal("700.00"),
    eliminado: true,
    cliente: {
      usuario_id: NumberInt(3),
      nombre: "María",
      apellido: "López",
      mail: "maria.lopez@mail.com",
    },
    lineas: [
      {
        detalle_id: NumberInt(9),
        producto_id: NumberInt(4),
        nombre_producto: "Carne",
        cantidad: NumberInt(1),
        precio_unitario: NumberDecimal("700.00"),
        subtotal: NumberDecimal("700.00"),
        eliminado: true,
      },
    ],
  });
  print("ERROR: el validador aceptó un documento inconsistente");
} catch (e) {
  print("Rechazado por el validador: " + e.message);
}
print("countDocuments() después de la prueba: " + db.pedidos.countDocuments());

print("\n== Índices de la colección ==");
printjson(db.pedidos.getIndexes());
