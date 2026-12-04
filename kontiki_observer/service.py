from typing import Literal

from kontiki.messaging import Messenger, on_event, rpc
from kontiki.task.task import task

from kontiki_observer import SERVICE_NAME, reading
from kontiki_observer.config import ServiceConfig
from kontiki_observer.delegate import Delegate
from kontiki_observer.models import Scope


class Service:
    name = SERVICE_NAME
    config_model = ServiceConfig
    delegate = Delegate()
    messenger = Messenger()

    @task(cron="app.cron", use_config=True)
    async def auto(self):
        await self.delegate.open_run(self.messenger, origin="auto")

    @rpc
    async def analyze(
        self,
        scope: Scope,
        window: Literal["1h", "6h", "24h", "7d"],
        question: str | None = None,
    ):
        return await self.delegate.open_run(
            self.messenger,
            origin="manual",
            scope=scope,
            window=window,
            question=question,
        )

    @on_event("ai.run.completed", in_session=True)
    async def on_completed(self, payload):
        await self.delegate.complete(payload)

    @on_event("ai.run.failed", in_session=True)
    async def on_failed(self, payload):
        await self.delegate.fail(payload)

    @task(interval="app.recover_interval_seconds", immediate=True)
    async def recover(self):
        await self.delegate.expire()

    @rpc
    async def census(self, scope: Scope, since: str | None, until: str | None):
        return await reading.census(self.messenger, scope, since, until)

    @rpc
    async def exceptions(self, scope: Scope, since: str | None, until: str | None):
        return await reading.exceptions(self.messenger, scope, since, until)

    @rpc
    async def flows(self, scope: Scope, since: str | None, until: str | None):
        return await reading.flows(self.messenger, scope, since, until)

    @rpc
    async def flow(self, flow_id: str):
        return await reading.flow(self.messenger, flow_id)

    @rpc
    async def failed_queues(self, scope: Scope):
        return await reading.failed_queues(self.messenger, scope)

    @rpc
    async def get_brief(self, scope: Scope):
        return self.delegate.get_brief(scope)

    @rpc
    async def list_reports(self):
        return self.delegate.list_reports()

    @rpc
    async def get_report(self, run_id: str):
        return self.delegate.get_report(run_id)
