import logging
import uuid
from datetime import datetime, timedelta, timezone
from pathlib import Path

from kontiki.delegate import ServiceDelegate

from kontiki_observer.journal.notes import NoteDraft
from kontiki_observer.journal.runs import now
from kontiki_observer.journal.store import Store
from kontiki_observer.models import Scope, scope_payload

WINDOWS = {"1h": 3600, "6h": 6 * 3600, "24h": 86400, "7d": 7 * 86400}

RESPONSE_SCHEMA = {
    "type": "object",
    "additionalProperties": False,
    "required": ["synthesis", "observations", "note_edits"],
    "properties": {
        "synthesis": {"type": "string", "minLength": 1},
        "observations": {
            "type": "array",
            "items": {
                "type": "object",
                "additionalProperties": False,
                "required": ["kind", "service", "text"],
                "properties": {
                    "kind": {"type": "string", "minLength": 1},
                    "service": {"type": "string", "minLength": 1},
                    "text": {"type": "string", "minLength": 1},
                    "severity": {"type": ["string", "null"]},
                    "flow_id": {"type": ["string", "null"]},
                    "exception_id": {"type": ["string", "null"]},
                    "context_id": {"type": ["string", "null"]},
                },
            },
        },
        "note_edits": {
            "type": "array",
            "items": {
                "type": "object",
                "additionalProperties": False,
                "required": ["op", "scope"],
                "properties": {
                    "op": {"enum": ["add", "confirm", "revise", "reopen", "retire"]},
                    "scope": {
                        "type": "object",
                        "additionalProperties": False,
                        "required": ["kind"],
                        "properties": {
                            "kind": {"enum": ["system", "group", "service"]},
                            "name": {"type": "string", "minLength": 1},
                        },
                    },
                    "id": {"type": "string", "minLength": 1},
                    "text": {"type": "string", "minLength": 1},
                    "question": {"type": "string", "minLength": 1},
                    "reason": {"type": "string", "minLength": 1},
                },
            },
        },
    },
}


class JournalDelegate(ServiceDelegate):
    def __init__(self, messenger):
        super().__init__()
        self._messenger = messenger

    async def setup(self):
        self._app = self.container.settings.app
        self._store = Store(self._app.sqlite_path)
        logging.info("kontiki-observer ready")

    async def stop(self):
        self._store.close()

    async def open_run(self, origin, scope=None, window=None, question=None):
        if origin == "auto":
            if self._store.runs.auto_pending():
                logging.warning("auto run already pending")
                return
            scope = Scope(kind="system")
            window = None
            since = self._store.runs.latest_auto_until()
            until = now()
        else:
            until_at = datetime.now(timezone.utc)
            since_at = until_at - timedelta(seconds=WINDOWS[window])
            since = since_at.isoformat()
            until = until_at.isoformat()
        instructions = _prompt(self._app.ai.prompt)
        payload = _input(
            self._store.notes, origin, scope, window, since, until, question
        )
        session = await self._messenger.open_session(peer="ai")
        run_id = str(uuid.uuid4())
        created_at = now()
        self._store.runs.create(run_id, origin, scope, window, since, until, created_at)
        await self.add_context({"instructions": instructions, "input": payload})
        await session.publish(
            "ai.run.requested",
            {
                "ref": run_id,
                "profile": self._app.ai.profile,
                "instructions": instructions,
                "input": payload,
                "response_schema": RESPONSE_SCHEMA,
            },
        )
        logging.info("run started id=%s origin=%s", run_id, origin)
        return {"id": run_id}

    async def complete(self, payload):
        def _normalize_observations(result):
            def _text(value):
                return isinstance(value, str) and value != ""

            raw = result["observations"] if "observations" in result else None
            if not isinstance(raw, list):
                return None, "Observation is incomplete."
            observations = []
            for item in raw:
                if not isinstance(item, dict):
                    return None, "Observation is incomplete."
                kind = item["kind"] if "kind" in item else None
                service = item["service"] if "service" in item else None
                text = item["text"] if "text" in item else None
                if not _text(kind) or not _text(service) or not _text(text):
                    return None, "Observation is incomplete."
                severity = item["severity"] if "severity" in item else None
                if severity is not None and kind != "anomaly":
                    return None, "Severity belongs only to anomaly."
                observations.append(
                    {
                        "kind": kind,
                        "service": service,
                        "text": text,
                        "severity": severity,
                        "flow_id": item["flow_id"] if "flow_id" in item else None,
                        "exception_id": (
                            item["exception_id"] if "exception_id" in item else None
                        ),
                        "context_id": (
                            item["context_id"] if "context_id" in item else None
                        ),
                    }
                )
            return observations, None

        ref = payload["ref"]
        run = self._store.runs.pending(ref)
        if run is None:
            logging.warning("run terminal ignored ref=%s", ref)
            return
        result = payload["result"]
        if not isinstance(result, dict) or "synthesis" not in result:
            self._store.runs.fail(ref, "UNUSABLE_RESULT", "Synthesis is empty.")
            logging.warning("run unusable id=%s", ref)
            return
        synthesis = result["synthesis"]
        if not isinstance(synthesis, str) or synthesis == "":
            self._store.runs.fail(ref, "UNUSABLE_RESULT", "Synthesis is empty.")
            logging.warning("run unusable id=%s", ref)
            return
        observations, message = _normalize_observations(result)
        if message:
            self._store.runs.fail(ref, "UNUSABLE_RESULT", message)
            logging.warning("run unusable id=%s", ref)
            return
        note_edits = []
        next_notes = None
        if run["origin"] == "auto":
            raw = result["note_edits"] if "note_edits" in result else None
            draft = NoteDraft(self._store.notes.load())
            message = draft.apply_edits(raw)
            if message:
                self._store.runs.fail(ref, "UNUSABLE_RESULT", message)
                logging.warning("run unusable id=%s", ref)
                return
            note_edits = draft.edits()
            next_notes = draft.rows()
        if not self._store.runs.ready(ref, synthesis, observations, note_edits):
            return
        if next_notes is not None:
            self._store.notes.replace(next_notes)
        logging.info("run ready id=%s origin=%s", ref, run["origin"])

    async def fail(self, payload):
        ref = payload["ref"]
        if not self._store.runs.fail(ref, payload["code"], payload["message"]):
            logging.warning("run terminal ignored ref=%s", ref)
            return
        logging.info("run failed id=%s code=%s", ref, payload["code"])

    async def expire(self):
        count = self._store.runs.expire(self._app.run_timeout_seconds)
        if count:
            logging.info("expired runs count=%s", count)

    def get_notes(self, scope):
        return self._store.notes.get(scope.kind, scope.name)

    def list_reports(self):
        return self._store.runs.list_reports()

    def get_report(self, run_id):
        return self._store.runs.get_report(run_id)


# -----
# Internal
# -----


def _prompt(path):
    text = Path(path).read_text()
    if text.endswith("\n"):
        text = text[:-1]
    return text


def _input(notes, origin, scope, window, since, until, question):
    if origin == "auto":
        return {
            "origin": origin,
            "scope": scope_payload(scope.kind, scope.name),
            "since": since,
            "until": until,
            "notes": notes.by_scope(),
        }
    view = notes.get(scope.kind, scope.name)
    return {
        "origin": origin,
        "scope": scope_payload(scope.kind, scope.name),
        "window": window,
        "since": since,
        "until": until,
        "notes": {
            "established": view["established"],
            "hypotheses": view["hypotheses"],
        },
        "question": question,
    }
