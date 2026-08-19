import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class DbHelper {
  static final DbHelper instance = DbHelper._internal();
  static Database? _db;

  DbHelper._internal();

  Future<Database> get db async {
    _db ??= await _initDb();
    return _db!;
  }

  Future<Database> _initDb() async {
    final dbPath = await getDatabasesPath();
    return openDatabase(
      join(dbPath, 'billeasy.db'),
      version: 3,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await _createCountersTable(db);
      // Seed bill_seq from existing data so numbering continues correctly
      // for shops upgrading from v1 instead of restarting at INV-0001.
      final existing = await db.rawQuery('SELECT COUNT(*) as c FROM bills');
      final seed = (existing.first['c'] as int?) ?? 0;
      await db.insert('app_counters', {'key': 'bill_seq', 'value': seed});
    }
    if (oldVersion < 3) {
      await _createMultiVerticalTables(db);
    }
  }

  Future<void> _createCountersTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS app_counters (
        key TEXT PRIMARY KEY,
        value INTEGER NOT NULL DEFAULT 0
      )
    ''');
  }

  // Phase 5: multi-vertical support (FMCG batch/expiry, Mobile/Electronics
  // IMEI-serial tracking, Restaurant table/order billing). Mirrors the
  // Supabase-side 0004 migration so the shape is ready for Phase 3/4 sync
  // later, even though nothing syncs yet.
  Future<void> _createMultiVerticalTables(Database db) async {
    // Free-form vertical-specific fields, JSON-encoded. Mirrors
    // products.custom_attributes jsonb in Supabase.
    await db.execute(
        "ALTER TABLE products ADD COLUMN custom_attributes TEXT");

    await db.execute('''
      CREATE TABLE product_units (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        product_id INTEGER NOT NULL,
        identifier TEXT NOT NULL,
        identifier_type TEXT NOT NULL DEFAULT 'imei',
        status TEXT NOT NULL DEFAULT 'in_stock',
        warranty_months INTEGER,
        sold_in_bill_id INTEGER,
        created_at TEXT,
        FOREIGN KEY (product_id) REFERENCES products(id)
      )
    ''');

    await db.execute('''
      CREATE TABLE product_batches (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        product_id INTEGER NOT NULL,
        batch_no TEXT NOT NULL,
        expiry_date TEXT,
        qty REAL NOT NULL DEFAULT 0,
        created_at TEXT,
        FOREIGN KEY (product_id) REFERENCES products(id)
      )
    ''');

    await db.execute('''
      CREATE TABLE restaurant_tables (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        seats INTEGER,
        status TEXT NOT NULL DEFAULT 'free',
        created_at TEXT
      )
    ''');

    await db.execute(
        "ALTER TABLE bills ADD COLUMN table_id INTEGER REFERENCES restaurant_tables(id)");
    await db.execute(
        "ALTER TABLE bills ADD COLUMN order_type TEXT NOT NULL DEFAULT 'retail'");
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE shops (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        gstin TEXT,
        address TEXT,
        mobile TEXT,
        logo_path TEXT,
        business_type TEXT,
        created_at TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE products (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        hsn_code TEXT,
        category TEXT,
        unit TEXT DEFAULT 'piece',
        selling_price REAL NOT NULL,
        purchase_price REAL,
        mrp REAL,
        gst_rate REAL DEFAULT 0,
        stock INTEGER DEFAULT 0,
        low_stock_alert INTEGER DEFAULT 5,
        barcode TEXT,
        is_active INTEGER DEFAULT 1,
        custom_attributes TEXT,
        created_at TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE customers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        mobile TEXT,
        address TEXT,
        gstin TEXT,
        total_due REAL DEFAULT 0,
        created_at TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE bills (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        bill_number TEXT NOT NULL UNIQUE,
        customer_id INTEGER,
        customer_name TEXT,
        subtotal REAL NOT NULL,
        total_gst REAL DEFAULT 0,
        discount REAL DEFAULT 0,
        total_amount REAL NOT NULL,
        payment_mode TEXT DEFAULT 'cash',
        amount_paid REAL DEFAULT 0,
        amount_due REAL DEFAULT 0,
        status TEXT DEFAULT 'paid',
        notes TEXT,
        created_at TEXT,
        FOREIGN KEY (customer_id) REFERENCES customers(id)
      )
    ''');

    await db.execute('''
      CREATE TABLE bill_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        bill_id INTEGER NOT NULL,
        product_id INTEGER NOT NULL,
        product_name TEXT NOT NULL,
        hsn_code TEXT,
        quantity REAL NOT NULL,
        unit TEXT,
        selling_price REAL NOT NULL,
        gst_rate REAL DEFAULT 0,
        gst_amount REAL DEFAULT 0,
        total REAL NOT NULL,
        FOREIGN KEY (bill_id) REFERENCES bills(id),
        FOREIGN KEY (product_id) REFERENCES products(id)
      )
    ''');

    await db.execute('''
      CREATE TABLE payments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        customer_id INTEGER NOT NULL,
        bill_id INTEGER,
        amount REAL NOT NULL,
        type TEXT NOT NULL,       -- 'credit' | 'payment'
        notes TEXT,
        created_at TEXT,
        FOREIGN KEY (customer_id) REFERENCES customers(id),
        FOREIGN KEY (bill_id) REFERENCES bills(id)
      )
    ''');

    await db.execute('''
      CREATE TABLE expenses (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        category TEXT NOT NULL,
        amount REAL NOT NULL,
        notes TEXT,
        created_at TEXT
      )
    ''');

    // Atomic sequence counters (e.g. 'bill_seq') so bill numbering doesn't
    // rely on COUNT(*), which reuses numbers after a delete and will collide
    // across devices once multi-device sync exists.
    await _createCountersTable(db);
    await db.insert('app_counters', {'key': 'bill_seq', 'value': 0});

    // Phase 5: multi-vertical tables (see _createMultiVerticalTables for
    // the upgrade-path version of the same schema). Created here directly
    // for fresh installs — restaurant_tables must exist before the
    // bills.table_id ALTER below.
    await db.execute('''
      CREATE TABLE product_units (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        product_id INTEGER NOT NULL,
        identifier TEXT NOT NULL,
        identifier_type TEXT NOT NULL DEFAULT 'imei',
        status TEXT NOT NULL DEFAULT 'in_stock',
        warranty_months INTEGER,
        sold_in_bill_id INTEGER,
        created_at TEXT,
        FOREIGN KEY (product_id) REFERENCES products(id)
      )
    ''');

    await db.execute('''
      CREATE TABLE product_batches (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        product_id INTEGER NOT NULL,
        batch_no TEXT NOT NULL,
        expiry_date TEXT,
        qty REAL NOT NULL DEFAULT 0,
        created_at TEXT,
        FOREIGN KEY (product_id) REFERENCES products(id)
      )
    ''');

    await db.execute('''
      CREATE TABLE restaurant_tables (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        seats INTEGER,
        status TEXT NOT NULL DEFAULT 'free',
        created_at TEXT
      )
    ''');

    await db.execute("ALTER TABLE bills ADD COLUMN table_id INTEGER REFERENCES restaurant_tables(id)");
    await db.execute("ALTER TABLE bills ADD COLUMN order_type TEXT NOT NULL DEFAULT 'retail'");
  }
}