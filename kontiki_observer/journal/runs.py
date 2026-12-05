# Journal of AI readings (opened via journal.Store).
#
#   table runs           one row per reading
#        │
#        └─ Runs
#              create → pending
#              ready(synthesis, observations, note_edits)
#              fail / expire → failed
#              list_reports → _summary rows
#              get_report  → _detail row
#
#   status: pending | ready | failed
#   origin: auto | manual
#
# Cursor for the next auto period: latest ready auto until_at.
#
import json
from datetime import datetime, timedelta, timezone


def now():
    return datetime.now(timezone.utc).isoformat()


class Runs:
    def __init__(self, conn):
        self._conn = conn
        self._conn.execute(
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
                synthesis TEXT,
                observations TEXT NOT NULL,
                note_edits TEXT NOT NULL,
                code TEXT,
                message TEXT,
                created_at TEXT NOT NULL
            )
            """
        )
        self._conn.commit()

    def create(self, run_id, origin, scope, window, since, until, created_at):
        with self._conn:
            self._conn.execute(
                """
                INSERT INTO runs (
                    id, origin, scope_kind, scope_name, window, since, until_at,
                    status, synthesis, observations, note_edits,
                    code, message, created_at
                ) VALUES (
                    ?, ?, ?, ?, ?, ?, ?,
                    'pending', NULL, '[]', '[]',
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

    def ready(self, run_id, synthesis, observations, note_edits):
        with self._conn:
            cur = self._conn.execute(
                """
                UPDATE runs
                SET status = 'ready', synthesis = ?,
                    observations = ?, note_edits = ?,
                    code = NULL, message = NULL
                WHERE id = ? AND status = 'pending'
                """,
                (
                    synthesis,
                    json.dumps(observations),
                    json.dumps(note_edits),
                    run_id,
                ),
            )
        return cur.rowcount == 1

    def fail(self, run_id, code, message):
        with self._conn:
            cur = self._conn.execute(
                """
                UPDATE runs
                SET status = 'failed', code = ?, message = ?,
                    synthesis = NULL,
                    observations = '[]', note_edits = '[]'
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
                    synthesis = NULL,
                    observations = '[]', note_edits = '[]'
                WHERE status = 'pending' AND created_at < ?
                """,
                (cutoff,),
            )
        return cur.rowcount

    def list_reports(self):
        rows = self._conn.execute(
            "SELECT * FROM runs ORDER BY created_at DESC, rowid DESC"
        ).fetchall()
        return [self._summary(row) for row in rows]

    def get_report(self, run_id):
        row = self._conn.execute(
            "SELECT * FROM runs WHERE id = ?",
            (run_id,),
        ).fetchone()
        if row is None:
            raise KeyError(run_id)
        return self._detail(row)

    def _summary(self, row):
        """list_reports row: id, at, origin, scope, window, status."""
        return {
            "id": row["id"],
            "at": row["created_at"],
            "origin": row["origin"],
            "scope": self._row_scope(row),
            "window": row["window"],
            "status": row["status"],
        }

    def _detail(self, row):
        """get_report row: summary plus synthesis, observations, note_edits, error."""
        report = self._summary(row)
        report["synthesis"] = row["synthesis"]
        report["observations"] = json.loads(row["observations"])
        report["note_edits"] = json.loads(row["note_edits"])
        report["code"] = row["code"]
        report["message"] = row["message"]
        return report

    def _row_scope(self, row):
        if row["scope_kind"] == "system":
            return {"kind": "system"}
        return {"kind": row["scope_kind"], "name": row["scope_name"]}
