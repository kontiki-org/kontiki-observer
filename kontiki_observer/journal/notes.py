# Mesh notes memory: one SQLite table, two roles (opened via journal.Store).
#
#   table notes          flat rows (id, scope, status, text, question, position)
#        │
#        ├─ Notes              persistence + read API
#        │     load / replace
#        │     get(kind, name) → {scope, established[], hypotheses[]}
#        │     by_scope()      → non-empty get() list (auto input)
#        │
#        └─ NoteDraft          in-memory copy for one auto complete
#              from Notes.load()
#              apply_edits(note_edits) → error or None
#              edits() → normalized ops for the run row
#              rows()  → next table for Notes.replace
#
# Read path:  Notes.get / Notes.by_scope  (RPC get_notes, AI input)
# Write path: NoteDraft.apply_edits → Runs.ready → Notes.replace
#
import uuid

from kontiki_observer.models import scope_payload

_UNKNOWN_ENTRY = "Note edit targets an unknown entry."
_INCOMPLETE_EDIT = "Note edit is incomplete."


class Notes:
    def __init__(self, conn):
        self._conn = conn
        self._conn.execute(
            """
            CREATE TABLE IF NOT EXISTS notes (
                id TEXT PRIMARY KEY,
                scope_kind TEXT NOT NULL,
                scope_name TEXT,
                status TEXT NOT NULL,
                text TEXT NOT NULL,
                question TEXT,
                position INTEGER NOT NULL
            )
            """
        )
        self._conn.commit()

    def load(self):
        rows = self._conn.execute(
            "SELECT * FROM notes ORDER BY position, rowid"
        ).fetchall()
        return [dict(row) for row in rows]

    def replace(self, entries):
        with self._conn:
            self._conn.execute("DELETE FROM notes")
            for entry in entries:
                self._conn.execute(
                    """
                    INSERT INTO notes (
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

    def get(self, kind, name):
        """Established and hypotheses for one scope, with scope payload."""
        content = self._split_by_status(kind, name, self.load())
        return {
            "scope": scope_payload(kind, name),
            "established": content["established"],
            "hypotheses": content["hypotheses"],
        }

    def by_scope(self):
        """Non-empty get() results, one per scope that has notes."""
        entries = self.load()
        scopes = []
        seen = set()
        for entry in entries:
            key = (entry["scope_kind"], entry["scope_name"])
            if key in seen:
                continue
            seen.add(key)
            scopes.append(key)
        result = []
        for kind, name in scopes:
            content = self._split_by_status(kind, name, entries)
            if content["established"] or content["hypotheses"]:
                result.append(
                    {
                        "scope": scope_payload(kind, name),
                        "established": content["established"],
                        "hypotheses": content["hypotheses"],
                    }
                )
        return result

    def _split_by_status(self, kind, name, entries):
        """Rows for one scope → established / hypotheses lists."""
        established = []
        hypotheses = []
        for entry in entries:
            if not self._same_scope(entry, kind, name):
                continue
            if entry["status"] == "established":
                established.append({"id": entry["id"], "text": entry["text"]})
            else:
                hypotheses.append(
                    {
                        "id": entry["id"],
                        "text": entry["text"],
                        "question": entry["question"],
                    }
                )
        return {"established": established, "hypotheses": hypotheses}

    def _same_scope(self, entry, kind, name):
        return entry["scope_kind"] == kind and entry["scope_name"] == name


class NoteDraft:
    """In-memory copy of the notes table for one auto completion."""

    def __init__(self, entries):
        self._original = {entry["id"]: entry for entry in entries}
        self._working = {entry["id"]: dict(entry) for entry in entries}
        self._order = [entry["id"] for entry in entries]
        self._edits = []
        self._next_position = 0
        for entry in entries:
            if entry["position"] > self._next_position:
                self._next_position = entry["position"]

    def apply_edits(self, edits):
        """Apply the AI edit list. Returns an error message, or None."""
        if not isinstance(edits, list):
            return _INCOMPLETE_EDIT
        for edit in edits:
            message = self._apply_edit(edit)
            if message:
                return message
        return None

    def edits(self):
        """Normalized note_edits for the run row."""
        return self._edits

    def rows(self):
        """Next table state for Notes.replace."""
        return [
            self._working[entry_id]
            for entry_id in self._order
            if entry_id in self._working
        ]

    # -----
    # Internal
    # -----

    def _apply_edit(self, edit):
        if not isinstance(edit, dict) or "op" not in edit:
            return _INCOMPLETE_EDIT
        op = edit["op"]
        scope = self._parse_scope(edit)
        if scope is None:
            return _INCOMPLETE_EDIT
        kind, name = scope
        if op == "add":
            return self._add(edit, kind, name)
        entry_id = edit["id"] if "id" in edit else None
        if not self._nonempty(entry_id):
            return _UNKNOWN_ENTRY
        if op == "confirm":
            return self._confirm(entry_id, kind, name)
        if op == "revise":
            return self._revise(edit, entry_id, kind, name)
        if op == "reopen":
            return self._reopen(edit, entry_id, kind, name)
        if op == "retire":
            return self._retire(edit, entry_id, kind, name)
        return _INCOMPLETE_EDIT

    def _parse_scope(self, edit):
        if "scope" not in edit or not isinstance(edit["scope"], dict):
            return None
        scope = edit["scope"]
        if "kind" not in scope:
            return None
        kind = scope["kind"]
        name = scope["name"] if "name" in scope else None
        if kind == "system":
            if name is not None:
                return None
            return kind, None
        if kind in ("group", "service") and self._nonempty(name):
            return kind, name
        return None

    def _existing(self, entry_id, kind, name, status):
        if entry_id not in self._original:
            return None
        entry = self._original[entry_id]
        if entry["status"] != status or not self._same_scope(entry, kind, name):
            return None
        return entry

    def _same_scope(self, entry, kind, name):
        return entry["scope_kind"] == kind and entry["scope_name"] == name

    def _nonempty(self, value):
        return isinstance(value, str) and value != ""

    def _add(self, edit, kind, name):
        text = edit["text"] if "text" in edit else None
        question = edit["question"] if "question" in edit else None
        if not self._nonempty(text) or not self._nonempty(question):
            return _INCOMPLETE_EDIT
        entry_id = str(uuid.uuid4())
        self._next_position += 1
        self._working[entry_id] = {
            "id": entry_id,
            "scope_kind": kind,
            "scope_name": name,
            "status": "hypothesis",
            "text": text,
            "question": question,
            "position": self._next_position,
        }
        self._order.append(entry_id)
        self._edits.append(
            {
                "op": "add",
                "scope": scope_payload(kind, name),
                "id": entry_id,
                "text": text,
                "question": question,
            }
        )
        return None

    def _confirm(self, entry_id, kind, name):
        entry = self._existing(entry_id, kind, name, "hypothesis")
        if entry is None or entry_id not in self._working:
            return _UNKNOWN_ENTRY
        self._working[entry_id]["status"] = "established"
        self._edits.append(
            {"op": "confirm", "scope": scope_payload(kind, name), "id": entry_id}
        )
        return None

    def _revise(self, edit, entry_id, kind, name):
        if entry_id not in self._working or not self._same_scope(
            self._working[entry_id], kind, name
        ):
            return _UNKNOWN_ENTRY
        text = self._working[entry_id]["text"]
        question = self._working[entry_id]["question"]
        published = {
            "op": "revise",
            "scope": scope_payload(kind, name),
            "id": entry_id,
        }
        if "text" in edit:
            if not self._nonempty(edit["text"]):
                return _INCOMPLETE_EDIT
            text = edit["text"]
            published["text"] = text
        if "question" in edit:
            if not self._nonempty(edit["question"]):
                return _INCOMPLETE_EDIT
            question = edit["question"]
            published["question"] = question
        self._working[entry_id]["text"] = text
        self._working[entry_id]["question"] = question
        self._edits.append(published)
        return None

    def _reopen(self, edit, entry_id, kind, name):
        entry = self._existing(entry_id, kind, name, "established")
        question = edit["question"] if "question" in edit else None
        if (
            entry is None
            or entry_id not in self._working
            or not self._nonempty(question)
        ):
            if not self._nonempty(question) and entry is not None:
                return _INCOMPLETE_EDIT
            return _UNKNOWN_ENTRY
        self._working[entry_id]["status"] = "hypothesis"
        self._working[entry_id]["question"] = question
        self._edits.append(
            {
                "op": "reopen",
                "scope": scope_payload(kind, name),
                "id": entry_id,
                "question": question,
            }
        )
        return None

    def _retire(self, edit, entry_id, kind, name):
        if entry_id not in self._working or not self._same_scope(
            self._working[entry_id], kind, name
        ):
            return _UNKNOWN_ENTRY
        reason = edit["reason"] if "reason" in edit else None
        if not self._nonempty(reason):
            return _INCOMPLETE_EDIT
        del self._working[entry_id]
        self._edits.append(
            {
                "op": "retire",
                "scope": scope_payload(kind, name),
                "id": entry_id,
                "reason": reason,
            }
        )
        return None
