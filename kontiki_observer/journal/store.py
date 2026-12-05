# Journal SQLite file: one connection, runs + notes facades.
#
#   Store(path)
#     └─ connection
#          ├─ runs   (Runs)
#          └─ notes  (Notes)
#
import sqlite3

from kontiki_observer.journal.notes import Notes
from kontiki_observer.journal.runs import Runs


class Store:
    def __init__(self, path):
        self._conn = sqlite3.connect(path)
        self._conn.row_factory = sqlite3.Row
        self._conn.execute("PRAGMA journal_mode=WAL")
        self.runs = Runs(self._conn)
        self.notes = Notes(self._conn)

    def close(self):
        self._conn.close()
