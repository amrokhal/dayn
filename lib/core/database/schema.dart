/// مخطط SQLite الكامل — §3.2 من تحليل المرحلة الأولى.
///
/// المبادئ (§3.1):
/// 1. المال أعداد صحيحة بالقروش — لا REAL ولا double أبدًا.
/// 2. الكميات أعداد صحيحة بالملي-وحدة (×1000).
/// 3. دفتر قيود واحد (`ledger_entries`) هو مصدر الحقيقة الوحيد للأرصدة.
/// 4. لا DELETE على السجلات المالية — الإلغاء بقيد عكسي.
/// 5. الأسعار التاريخية محفوظة في `invoice_items`.
/// 6. منع التكرار عبر `idempotency_key` الفريد.
/// 7. التواريخ أعداد صحيحة (epoch milliseconds UTC).
class Schema {
  Schema._();

  /// كل جمل CREATE TABLE / INDEX بترتيب الإنشاء.
  static const List<String> createStatements = [
    '''
    CREATE TABLE customers (
      id          TEXT PRIMARY KEY,
      name        TEXT NOT NULL,
      phone       TEXT,
      notes       TEXT,
      is_archived INTEGER NOT NULL DEFAULT 0,
      created_at  INTEGER NOT NULL,
      updated_at  INTEGER NOT NULL
    )
    ''',
    '''
    CREATE INDEX idx_customers_name ON customers(name COLLATE NOCASE)
    ''',
    '''
    CREATE INDEX idx_customers_archived ON customers(is_archived)
    ''',
    '''
    CREATE TABLE products (
      id              TEXT PRIMARY KEY,
      name            TEXT NOT NULL UNIQUE COLLATE NOCASE,
      default_unit    TEXT NOT NULL DEFAULT 'قطعة',
      last_unit_price INTEGER,
      created_at      INTEGER NOT NULL,
      updated_at      INTEGER NOT NULL
    )
    ''',
    '''
    CREATE INDEX idx_products_name ON products(name COLLATE NOCASE)
    ''',
    '''
    CREATE TABLE ledger_entries (
      id               TEXT PRIMARY KEY,
      customer_id      TEXT NOT NULL REFERENCES customers(id),
      entry_type       TEXT NOT NULL
                       CHECK (entry_type IN ('purchase','payment','correction','reversal')),
      amount           INTEGER NOT NULL CHECK (amount != 0),
      source_type      TEXT NOT NULL
                       CHECK (source_type IN ('invoice','payment','adjustment')),
      source_id        TEXT,
      related_entry_id TEXT REFERENCES ledger_entries(id),
      occurred_at      INTEGER NOT NULL,
      created_at       INTEGER NOT NULL,
      note             TEXT,
      is_void          INTEGER NOT NULL DEFAULT 0
    )
    ''',
    '''
    CREATE INDEX idx_ledger_customer
      ON ledger_entries(customer_id, occurred_at DESC)
    ''',
    '''
    CREATE INDEX idx_ledger_source
      ON ledger_entries(source_type, source_id)
    ''',
    '''
    CREATE INDEX idx_ledger_created ON ledger_entries(created_at DESC)
    ''',
    '''
    CREATE TABLE invoices (
      id              TEXT PRIMARY KEY,
      customer_id     TEXT NOT NULL REFERENCES customers(id),
      invoice_number  INTEGER NOT NULL UNIQUE,
      total_amount    INTEGER NOT NULL CHECK (total_amount >= 0),
      occurred_at     INTEGER NOT NULL,
      created_at      INTEGER NOT NULL,
      note            TEXT,
      is_void         INTEGER NOT NULL DEFAULT 0,
      void_reason     TEXT,
      idempotency_key TEXT NOT NULL UNIQUE
    )
    ''',
    '''
    CREATE INDEX idx_invoices_customer
      ON invoices(customer_id, occurred_at DESC)
    ''',
    '''
    CREATE INDEX idx_invoices_number ON invoices(invoice_number)
    ''',
    '''
    CREATE TABLE invoice_items (
      id             TEXT PRIMARY KEY,
      invoice_id     TEXT NOT NULL REFERENCES invoices(id),
      product_id     TEXT REFERENCES products(id),
      product_name   TEXT NOT NULL,
      unit           TEXT NOT NULL,
      quantity_milli INTEGER NOT NULL CHECK (quantity_milli > 0),
      unit_price     INTEGER NOT NULL CHECK (unit_price >= 0),
      line_total     INTEGER NOT NULL CHECK (line_total >= 0),
      sort_order     INTEGER NOT NULL DEFAULT 0,
      CHECK (line_total = (quantity_milli * unit_price + 500) / 1000)
    )
    ''',
    '''
    CREATE INDEX idx_items_invoice ON invoice_items(invoice_id, sort_order)
    ''',
    '''
    CREATE TABLE payments (
      id              TEXT PRIMARY KEY,
      customer_id     TEXT NOT NULL REFERENCES customers(id),
      amount          INTEGER NOT NULL CHECK (amount > 0),
      occurred_at     INTEGER NOT NULL,
      created_at      INTEGER NOT NULL,
      note            TEXT,
      is_void         INTEGER NOT NULL DEFAULT 0,
      void_reason     TEXT,
      idempotency_key TEXT NOT NULL UNIQUE
    )
    ''',
    '''
    CREATE INDEX idx_payments_customer
      ON payments(customer_id, occurred_at DESC)
    ''',
    '''
    CREATE TABLE settings (
      key   TEXT PRIMARY KEY,
      value TEXT NOT NULL
    )
    ''',
    '''
    CREATE TABLE app_meta (
      key   TEXT PRIMARY KEY,
      value TEXT NOT NULL
    )
    ''',
  ];

  /// أسماء الجداول الثمانية (للاختبارات والتحقق).
  static const List<String> tableNames = [
    'customers',
    'products',
    'ledger_entries',
    'invoices',
    'invoice_items',
    'payments',
    'settings',
    'app_meta',
  ];
}
