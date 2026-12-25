"""Run the actual active task predicate and stock decrement SQL against SQLite."""
import unittest, re
import cycle04_sqlite_smoke as previous
ROOT, REPO = previous.ROOT, previous.REPO

class Cycle05(previous.SchemaSmoke):
    def test_assigned_tasks_follow_server_snapshot(self):
        c = self.db
        for i in (1,2,3):
            c.execute("INSERT INTO orders(id,code,customerId,storeId,merchantId,riderId,status,createdAt,updatedAt) VALUES(?,?,1,1,1,10,'IN_DELIVERY','now','now')",(i,f'o{i}'))
        for i in (2,3):
            c.execute("INSERT INTO remote_orders VALUES(?,?,'store','IN_DELIVERY','now')",(f'r{i}',i))
        c.execute("INSERT INTO remote_driver_queue VALUES(10,'r2')")
        c.execute("INSERT INTO remote_driver_queue VALUES(20,'r3')")
        condition = re.search(r'where.add\("(\(status != \'IN_DELIVERY\'.*?\))"\);',REPO).group(1)
        self.assertEqual([r[0] for r in c.execute("SELECT id FROM orders WHERE riderId = ? AND "+condition+" ORDER BY id",(10,10))], [1,2])
        c.execute("DELETE FROM remote_driver_queue WHERE userId=10")
        self.assertEqual([r[0] for r in c.execute("SELECT id FROM orders WHERE riderId = ? AND "+condition,(10,10))], [1])
    def test_pos_stock_cannot_overdraw_or_cross_store(self):
        c = self.db
        for store, remote in [(1,None),(2,None),(1,'remote-3')]:
            c.execute("INSERT INTO products(storeId,name,stock,remoteId) VALUES (?,'p',3,?)",(store,remote))
        source = (ROOT/'lib/data/engine_orders.dart').read_text()
        sql = re.search(r"'(UPDATE products SET stock = stock - \? WHERE id = \? AND storeId = \? AND stock >= \? AND \(remoteId IS NULL OR remoteId = \?\))'",source).group(1)
        self.assertEqual(c.execute(sql,(4,1,1,4,'')).rowcount,0)
        self.assertEqual(c.execute(sql,(1,2,1,1,'')).rowcount,0)
        self.assertEqual(c.execute(sql,(1,3,1,1,'')).rowcount,0)
        self.assertEqual(c.execute(sql,(2,1,1,2,'')).rowcount,1)
        self.assertEqual(c.execute("SELECT stock FROM products WHERE id=1").fetchone()[0],1)
if __name__ == '__main__':
    unittest.main(verbosity=2)
