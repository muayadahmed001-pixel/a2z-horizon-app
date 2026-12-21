"""Exercise actual SQLite DDL and the driver queue SQL without Flutter SDK."""
import pathlib, re, sqlite3, unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
SCHEMA = (ROOT / 'lib/data/db.dart').read_text()
REPO = (ROOT / 'lib/data/repos.dart').read_text()

def application_ddl(table):
    start = SCHEMA.index('  static Future<void> createSchema')
    return re.search(r"CREATE TABLE IF NOT EXISTS " + table + r" \([\s\S]+?\)'''", SCHEMA[start:]).group()[:-3]

class SchemaSmoke(unittest.TestCase):
    def setUp(self):
        self.db = sqlite3.connect(':memory:')
        for table in ['stores', 'products', 'product_variants', 'orders', 'remote_orders', 'remote_driver_queue']:
            self.db.execute(application_ddl(table))
        for table in ['products','product_variants']:
            self.db.execute(f"CREATE UNIQUE INDEX idx_{table}_remote_id ON {table}(remoteId) WHERE remoteId IS NOT NULL AND remoteId != ''")
        self.db.execute("CREATE UNIQUE INDEX idx_stores_remote_id ON stores(remoteId) WHERE remoteId IS NOT NULL AND remoteId != ''")
    def tearDown(self):
        self.db.close()
    def test_remote_ids_are_unique_but_multiple_local_products_allowed(self):
        c = self.db
        for rid in [None, None, 'p-1']:
            c.execute("INSERT INTO products(storeId,name,remoteId) VALUES (1,'p',?)", (rid,))
        with self.assertRaises(sqlite3.IntegrityError):
            c.execute("INSERT INTO products(storeId,name,remoteId) VALUES (2,'p','p-1')")
        for rid in [None,'v-1']:
            c.execute("INSERT INTO product_variants(storeId,productId,optionsJson,remoteId,createdAt) VALUES(1,1,?,?,'now')",(str(rid),rid))
        with self.assertRaises(sqlite3.IntegrityError):
            c.execute("INSERT INTO product_variants(storeId,productId,optionsJson,remoteId,createdAt) VALUES(1,2,'x','v-1','now')")
    def test_queue_filters_remote_visibility_and_preserves_local(self):
        c = self.db
        for i in (1,2,3):
            c.execute("INSERT INTO orders(id,code,customerId,storeId,merchantId,status,createdAt,updatedAt) VALUES(?, ?,1,1,1,'CONFIRMED','now','now')", (i,f'o{i}'))
        for i in (2,3):
            c.execute("INSERT INTO remote_orders VALUES(?,?,'store','CONFIRMED','now')", (f'r{i}',i))
        c.execute("INSERT INTO remote_driver_queue VALUES(10,'r2')")
        c.execute("INSERT INTO remote_driver_queue VALUES(20,'r3')")
        sql = re.search(r'Future<List<Order>> queueForDrivers.*?rawQuery\("""([\s\S]+?)"""',REPO,re.S).group(1)
        self.assertEqual([r[0] for r in c.execute(sql,(10,))], [1,2])
        self.assertEqual([r[0] for r in c.execute(sql,(20,))], [1,3])
        c.execute("DELETE FROM remote_driver_queue WHERE userId=10")
        self.assertEqual([r[0] for r in c.execute(sql,(10,))], [1])
    def test_migration_excludes_server_pins(self):
        c = self.db
        for i in (1,2,3):
            c.execute("INSERT INTO orders(id,code,customerId,storeId,merchantId,status,deliveryPin,createdAt,updatedAt) VALUES(?,?,1,1,1,'PENDING',?,'now','now')", (i,f'o{i}', '' if i != 3 else '1234'))
        c.execute("INSERT INTO remote_orders VALUES('remote',2,'store','PENDING','now')")
        query = re.search(r"final legacyPins = await db.query\('orders', columns: \['id'\], where: \"([^\"]+)\"\)",SCHEMA).group(1)
        self.assertEqual([r[0] for r in c.execute("SELECT id FROM orders WHERE "+query)], [1,3])
if __name__ == '__main__':
    unittest.main(verbosity=2)
