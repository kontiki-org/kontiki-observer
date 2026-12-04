import logging
import uuid
from datetime import datetime, timedelta, timezone
from pathlib import Path

from kontiki.delegate import ServiceDelegate

from kontiki_observer.brief import body, page, pages
from kontiki_observer.models import Scope, scope_payload
from kontiki_observer.report import RESPONSE_SCHEMA, accept
from kontiki_observer.store import Store, now

WINDOWS = {"1h": 3600, "6h": 6 * 3600, "24h": 86400, "7d": 7 * 86400}
PROFILE = "ops"


class Delegate(ServiceDelegate):
    async def setup(self):
        self._app = self.container.settings.app
        self._store = Store(self._app.sqlite_path)
        logging.info("kontiki-observer ready")

    async def stop(self):
        self._store.close()

    async def open_run(self, messenger, origin, scope=None, window=None, question=None):
        if origin == "auto":
            if self._store.auto_pending():
                logging.warning("auto run already pending")
                return
            scope = Scope(kind="system")
            window = None
            since = self._store.latest_auto_until()
            until = now()
        else:
            until_at = datetime.now(timezone.utc)
            since_at = until_at - timedelta(seconds=WINDOWS[window])
            since = since_at.isoformat()
            until = until_at.isoformat()
        instructions = _prompt(self._app.prompt)
        payload = _input(self._store, origin, scope, window, since, until, question)
        session = await messenger.open_session(peer="ai")
        run_id = str(uuid.uuid4())
        created_at = now()
        self._store.create_run(run_id, origin, scope, window, since, until, created_at)
        await session.publish(
            "ai.run.requested",
            {
                "ref": run_id,
                "profile": PROFILE,
                "instructions": instructions,
                "input": payload,
                "response_schema": RESPONSE_SCHEMA,
            },
        )
        logging.info("run started id=%s origin=%s", run_id, origin)
        return {"id": run_id}

    async def complete(self, payload):
        ref = payload["ref"]
        run = self._store.pending(ref)
        if run is None:
            logging.warning("run terminal ignored ref=%s", ref)
            return
        message, report = accept(
            payload["result"], run["origin"], self._store.entries()
        )
        if message:
            self._store.fail(ref, "UNUSABLE_RESULT", message)
            logging.warning("run unusable id=%s", ref)
            return
        applied = self._store.ready(
            ref,
            report["synthesis"],
            report["observations"],
            report["trait"],
            report["brief_edits"],
            report["entries"],
        )
        if applied:
            logging.info("run ready id=%s origin=%s", ref, run["origin"])

    async def fail(self, payload):
        ref = payload["ref"]
        if not self._store.fail(ref, payload["code"], payload["message"]):
            logging.warning("run terminal ignored ref=%s", ref)
            return
        logging.info("run failed id=%s code=%s", ref, payload["code"])

    async def expire(self):
        count = self._store.expire(self._app.run_timeout_seconds)
        if count:
            logging.info("expired runs count=%s", count)

    def get_brief(self, scope):
        return page(scope.kind, scope.name, self._store.entries())

    def list_reports(self):
        return self._store.list_reports()

    def get_report(self, run_id):
        return self._store.get_report(run_id)


def _prompt(path):
    text = Path(path).read_text()
    if text.endswith("\n"):
        text = text[:-1]
    return text


def _input(store, origin, scope, window, since, until, question):
    if origin == "auto":
        return {
            "origin": origin,
            "scope": scope_payload(scope.kind, scope.name),
            "since": since,
            "until": until,
            "briefs": pages(store.entries()),
        }
    return {
        "origin": origin,
        "scope": scope_payload(scope.kind, scope.name),
        "window": window,
        "since": since,
        "until": until,
        "brief": body(scope.kind, scope.name, store.entries()),
        "question": question,
    }
