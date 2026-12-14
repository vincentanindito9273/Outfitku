import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class DatabaseHelper {
  DatabaseHelper._();
  static final DatabaseHelper instance = DatabaseHelper._();
  static Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'outfitku.db');
    _database = await openDatabase(
      path,
      version: 2,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE products (
            id INTEGER PRIMARY KEY,
            name TEXT NOT NULL,
            category TEXT NOT NULL,
            description TEXT,
            price INTEGER NOT NULL,
            image TEXT,
            rating REAL NOT NULL DEFAULT 0,
            image_color INTEGER NOT NULL DEFAULT 4293980400,
            has_sizes INTEGER NOT NULL DEFAULT 1
          )
        ''');
        await db.execute('''
          CREATE TABLE product_variants (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            product_id INTEGER NOT NULL,
            size TEXT NOT NULL,
            color TEXT NOT NULL DEFAULT 'Black',
            stock INTEGER NOT NULL DEFAULT 0 CHECK(stock >= 0),
            FOREIGN KEY(product_id) REFERENCES products(id) ON DELETE CASCADE,
            UNIQUE(product_id, size, color)
          )
        ''');
        await db.execute('''CREATE TABLE orders (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          order_code TEXT NOT NULL,
          order_date TEXT NOT NULL,
          payment_method TEXT NOT NULL,
          payment_status TEXT NOT NULL DEFAULT 'Menunggu pembayaran',
          total INTEGER NOT NULL
        )''');
        await db.execute('''CREATE TABLE order_items (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          order_id INTEGER NOT NULL,
          product_id INTEGER NOT NULL,
          product_name TEXT NOT NULL,
          size TEXT NOT NULL,
          color TEXT NOT NULL,
          price INTEGER NOT NULL,
          quantity INTEGER NOT NULL,
          FOREIGN KEY(order_id) REFERENCES orders(id) ON DELETE CASCADE
        )''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('''CREATE TABLE orders (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            order_code TEXT NOT NULL,
            order_date TEXT NOT NULL,
            payment_method TEXT NOT NULL,
            payment_status TEXT NOT NULL DEFAULT 'Menunggu pembayaran',
            total INTEGER NOT NULL
          )''');
          await db.execute('''CREATE TABLE order_items (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            order_id INTEGER NOT NULL,
            product_id INTEGER NOT NULL,
            product_name TEXT NOT NULL,
            size TEXT NOT NULL,
            color TEXT NOT NULL,
            price INTEGER NOT NULL,
            quantity INTEGER NOT NULL,
            FOREIGN KEY(order_id) REFERENCES orders(id) ON DELETE CASCADE
          )''');
        }
      },
      onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON'),
    );
    return _database!;
  }

  Future<void> initializeWithProducts(List<Map<String, dynamic>> products) async {
    final db = await database;
    final count = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM products')) ?? 0;
    if (count > 0) return;

    await db.transaction((txn) async {
      for (final product in products) {
        await txn.insert('products', product);
        final hasSizes = product['has_sizes'] == 1;
        if (hasSizes) {
          for (final size in ['S', 'M', 'L', 'XL']) {
            final stock = size == 'S' ? 10 : size == 'M' ? 15 : size == 'L' ? 10 : 5;
            await txn.insert('product_variants', {
              'product_id': product['id'], 'size': size, 'color': 'Black', 'stock': stock,
            });
          }
        } else {
          // Necklace dan Sling Bag tidak memiliki pilihan ukuran.
          // Stok barang tetap dicatat sebagai satu variasi tanpa ukuran pakaian.
          await txn.insert('product_variants', {
            'product_id': product['id'], 'size': '-', 'color': 'Black', 'stock': 10,
          });
        }
      }
    });
  }

  Future<List<Map<String, dynamic>>> getProducts() async {
    final db = await database;
    return db.query('products', orderBy: 'id ASC');
  }

  Future<List<Map<String, dynamic>>> getVariants(int productId) async {
    final db = await database;
    return db.query('product_variants', where: 'product_id = ?', whereArgs: [productId]);
  }

  Future<int?> checkout({
    required List<Map<String, dynamic>> items,
    required String paymentMethod,
    required int total,
  }) async {
    final db = await database;
    try {
      return await db.transaction<int>((txn) async {
        final now = DateTime.now();
        final orderCode = 'OF${now.millisecondsSinceEpoch}';
        final orderId = await txn.insert('orders', {
          'order_code': orderCode,
          'order_date': now.toIso8601String(),
          'payment_method': paymentMethod,
          'payment_status': paymentMethod == 'COD' ? 'Bayar di tempat' : 'Menunggu pembayaran',
          'total': total,
        });
        for (final item in items) {
          final quantity = item['quantity'] as int;
          final changed = await txn.rawUpdate(
            'UPDATE product_variants SET stock = stock - ? WHERE id = ? AND stock >= ?',
            [quantity, item['variant_id'], quantity],
          );
          if (changed != 1) throw StateError('Stok tidak mencukupi');
          await txn.insert('order_items', {
            'order_id': orderId,
            'product_id': item['product_id'],
            'product_name': item['product_name'],
            'size': item['size'],
            'color': item['color'],
            'price': item['price'],
            'quantity': quantity,
          });
        }
        return orderId;
      });
    } catch (_) {
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> getOrders() async {
    final db = await database;
    return db.query('orders', orderBy: 'id DESC');
  }

  Future<List<Map<String, dynamic>>> getOrderItems(int orderId) async {
    final db = await database;
    return db.query('order_items', where: 'order_id = ?', whereArgs: [orderId]);
  }

}
