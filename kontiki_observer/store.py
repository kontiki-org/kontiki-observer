import json
import sqlite3
from datetime import datetime, timedelta, timezone


def now():
    return datetime.now(timezone.utc).isoformat()


class Store:
    def __init__(self, path):
        self._conn = sqlite3.connect(path)
        self._conn.row_factory = sqlite3.Row
        self._conn.execute("PRAGMA journal_mode=WAL")
        self._conn.executescript(
            """
            CREATE TABLE IF NOT EXISTS runs (
                id TEXT PRIMARY KEY,
                origin TEXT NOT NULL,
                scope_kind TEXT NOT NULL,
                scope_name TEXT,
                window TEXT,
                since TEXT,
                until_at TEXT NOT NULL,
                status TEXT NOT NULL,
                trait TEXT,
                synthesis TEXT,
                observations TEXT NOT NULL,
                brief_edits TEXT NOT NULL,
                code TEXT,
                message TEXT,
                created_at TEXT NOT NULL
            );
            CREATE TABLE IF NOT EXISTS brief_entries (
                id TEXT PRIMARY KEY,
                scope_kind TEXT NOT NULL,
                scope_name TEXT,
                status TEXT NOT NULL,
                text TEXT NOT NULL,
                question TEXT,
                position INTEGER NOT NULL
            );
            """
        )
        self._conn.commit()

    def close(self):
        self._conn.close()

    def create_run(self, run_id, origin, scope, window, since, until, created_at):
        with self._conn:
            self._conn.execute(
                """
                INSERT INTO runs (
                    id, origin, scope_kind, scope_name, window, since, until_at,
                    status, trait, synthesis, observations, brief_edits,
                    code, message, created_at
                ) VALUES (
                    ?, ?, ?, ?, ?, ?, ?,
                    'pending', NULL, NULL, '[]', '[]',
                    NULL, NULL, ?
                )
                """,
                (
                    run_id,
                    origin,
                    scope.kind,
                    scope.name,
                    window,
                    since,
                    until,
                    created_at,
                ),
            )

    def pending(self, run_id):
        row = self._conn.execute(
            "SELECT * FROM runs WHERE id = ? AND status = 'pending'",
            (run_id,),
        ).fetchone()
        return row

    def auto_pending(self):
        row = self._conn.execute(
            """
            SELECT 1 FROM runs
            WHERE origin = 'auto' AND status = 'pending'
            LIMIT 1
            """
        ).fetchone()
        return row is not None

    def latest_auto_until(self):
        row = self._conn.execute(
            """
            SELECT until_at FROM runs
            WHERE origin = 'auto' AND status = 'ready'
            ORDER BY created_at DESC, rowid DESC
            LIMIT 1
            """
        ).fetchone()
        if row is None:
            return None
        return row["until_at"]

    def ready(self, run_id, synthesis, observations, trait, brief_edits, entries):
        with self._conn:
            cur = self._conn.execute(
                """
                UPDATE runs
                SET status = 'ready', trait = ?, synthesis = ?,
                    observations = ?, brief_edits = ?,
                    code = NULL, message = NULL
                WHERE id = ? AND status = 'pending'
                """,
                (
                    trait,
                    synthesis,
                    json.dumps(observations),
                    json.dumps(brief_edits),
                    run_id,
                ),
            )
            if cur.rowcount != 1:
                return False
            if entries is not None:
                self._replace_entries(entries)
        return True

    def fail(self, run_id, code, message):
        with self._conn:
            cur = self._conn.execute(
                """
                UPDATE runs
                SET status = 'failed', code = ?, message = ?,
                    trait = NULL, synthesis = NULL,
                    observations = '[]', brief_edits = '[]'
                WHERE id = ? AND status = 'pending'
                """,
                (code, message, run_id),
            )
        return cur.rowcount == 1

    def expire(self, timeout_seconds):
        cutoff = (
            datetime.now(timezone.utc) - timedelta(seconds=timeout_seconds)
        ).isoformat()
        with self._conn:
            cur = self._conn.execute(
                """
                UPDATE runs
                SET status = 'failed', code = 'EXPIRED', message = 'Run timed out.',
                    trait = NULL, synthesis = NULL,
                    observations = '[]', brief_edits = '[]'
                WHERE status = 'pending' AND created_at < ?
                """,
                (cutoff,),
            )
        return cur.rowcount

    def entries(self):
        rows = self._conn.execute(
            "SELECT * FROM brief_entries ORDER BY position, rowid"
        ).fetchall()
        return [dict(row) for row in rows]

    def list_reports(self):
        rows = self._conn.execute(
            "SELECT * FROM runs ORDER BY created_at DESC, rowid DESC"
        ).fetchall()
        return [_index(row) for row in rows]

    def get_report(self, run_id):
        row = self._conn.execute(
            "SELECT * FROM runs WHERE id = ?",
            (run_id,),
        ).fetchone()
        if row is None:
            raise KeyError(run_id)
        return _report(row)

    def _replace_entries(self, entries):
        self._conn.execute("DELETE FROM brief_entries")
        for entry in entries:
            self._conn.execute(
                """
                INSERT INTO brief_entries (
                    id, scope_kind, scope_name, status, text, question, position
                ) VALUES (?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    entry["id"],
                    entry["scope_kind"],
                    entry["scope_name"],
                    entry["status"],
                    entry["text"],
                    entry["question"],
                    entry["position"],
                ),
            )


def _index(row):
    return {
        "id": row["id"],
        "at": row["created_at"],
        "origin": row["origin"],
        "scope": _scope(row),
        "window": row["window"],
        "status": row["status"],
        "trait": row["trait"],
    }


def _report(row):
    report = _index(row)
    report["synthesis"] = row["synthesis"]
    report["observations"] = json.loads(row["observations"])
    report["brief_edits"] = json.loads(row["brief_edits"])
    report["code"] = row["code"]
    report["message"] = row["message"]
    return report


def _scope(row):
    if row["scope_kind"] == "system":
        return {"kind": "system"}
    return {"kind": row["scope_kind"], "name": row["scope_name"]}
