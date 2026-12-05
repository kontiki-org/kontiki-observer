# kontiki-observer

Mesh reading service for [Kontiki](https://github.com/kontiki-org/kontiki).

It opens a session to [kontiki-ai](https://github.com/kontiki-org/kontiki-ai),
gives the model a bounded view of the Registry plus its own notes, then stores
the synthesis and (on cron runs) updates notes. One replica, one SQLite file.
It does not call the model itself, replay or drop messages, or read logs.

```text
┌──────────────┐  cron | analyze              ┌──────────────────┐
│  site / TUI  │ ────────────────────────────►│ kontiki-observer │◄──┐
└──────────────┘                              └────────┬─────────┘   │
                                                       │             │ tools (census, …)
                                  open_session(peer=ai)│             │ ai.run.completed
                                  ai.run.requested     │             │ ai.run.failed
                                                       ▼             │
                                              ┌────────────────┐     │
                                              │  kontiki-ai    │─────┘
                                              │                │──► LLM
                                              └────────────────┘
```

Service name: `kontiki-observer`. Framework options (`kontiki.*`) are documented
with Kontiki. Map peer `ai` to `kontiki-ai` in site config. Restart after a YAML
change. An invalid config fails at startup.

KontikiTUI shows **AI Reports** when a live instance exposes `list_reports`,
`get_report`, and `get_notes`. Product detail: [`docs/activity-analysis.md`](docs/activity-analysis.md).
Contract detail: [`docs/observer-service.md`](docs/observer-service.md).

| Image | Kontiki |
|--------|---------|
| `ghcr.io/kontiki-org/kontiki-observer:0.2.0` | `==2.7.0` |

## Readings

Two origins share the journal.

**`auto`** — cron task. Whole mesh (`system`). Period from the previous ready
auto run to now (first run starts at Registry `retained_from`). May rewrite
**notes**. Only one auto pending at a time.

**`manual`** — RPC `analyze`. Returns `{id}` immediately. Scope is `system`, a
group, or a service. Window is `1h`, `6h`, `24h`, or `7d`. Optional `question`
enters that run’s `input` only. Stores the **report**; does not apply note
edits. May run while an auto is pending.

```python
await self.messenger.call(
    "kontiki-observer",
    "analyze",
    {
        "scope": {"kind": "group", "name": "earth"},
        "window": "24h",
        "question": None,
    },
)
```

The observer opens `open_session(peer="ai")`, publishes `ai.run.requested` with
`ai.profile`, the prompt file contents, `response_schema`, and `input`. `ref` is
the run id. Terminals arrive on `@on_event(..., in_session=True)`. If either
process dies mid-run, the session is gone; the run stays `pending` until
`run_timeout_seconds`, then `failed` (`EXPIRED`).

### Journal RPCs

| RPC | Role |
|-----|------|
| `list_reports` | Journal index, newest first. |
| `get_report` | One report: synthesis, observations, note edits / failure. |
| `get_notes` | Established entries and hypotheses for one scope. |

### Tool RPCs

Allowlisted on the kontiki-ai profile used for these runs. They call
ServiceRegistry, then clip: scope, period, exclusion of analysis traffic
(`kontiki-ai`, `kontiki-observer`, census RPCs). Entrypoint catalogues and failed
message bodies are not returned. Replay/drop failed messages are not tools.

| RPC | Role |
|-----|------|
| `census` | Instances: service, group, status, versions. |
| `exceptions` | Filtered exception index. |
| `flows` | Bounded flow summaries. |
| `flow` | Hop tree for one `flow_id`. |
| `failed_queues` | Competing failed-queue counts. |

`census`, `exceptions`, `flows`, `flow`, and `failed_queues` include
`retained_from` and `covered`. `covered` false means a data gap (empty tracker
or retention hole).

## Notes

Per-scope page with `established` (confirmed across auto runs) and
`hypotheses` (plus the question that would confirm or drop them). Only **auto**
applies `note_edits`. Untouched entries stay. `confirm` / `reopen` target
entries that already existed before the run.

| Op | Effect |
|----|--------|
| `add` | New hypothesis. |
| `confirm` | Existing hypothesis → established. |
| `revise` | Text changes; status unchanged. |
| `reopen` | Established → hypothesis. |
| `retire` | Removed from notes; reason stays in the report. |

## `app`

| Key | Description |
|-----|-------------|
| `app.sqlite_path` | Journal and notes SQLite file. |
| `app.cron` | Cron expression for auto readings. |
| `app.ai.profile` | kontiki-ai profile name for these runs. |
| `app.ai.prompt` | Path to the instruction file (reread each run). |
| `app.run_timeout_seconds` | Pending → `EXPIRED` after this many seconds. Keep above the profile `max_run_seconds`. |
| `app.recover_interval_seconds` | How often to scan for expired pending runs. |

```yaml
app:
  sqlite_path: /var/lib/kontiki-observer/observer.sqlite
  cron: "0 7 * * *"
  ai:
    profile: ops
    prompt: /etc/kontiki-observer/prompts/reading.md
  run_timeout_seconds: 900
  recover_interval_seconds: 60
```

Broker URL and peers (`ai: kontiki-ai`) come from site `--config` files, not
from the image.

## Install

```bash
pip install kontiki-observer
```

The package version is the image tag. After install the command is
`kontiki-observer`.

## Run

The image does not choose the broker URL. Pass it with `--config`.

```bash
docker run --rm \
  -v "$PWD/config:/config:ro" \
  -v observer-data:/var/lib/kontiki-observer \
  ghcr.io/kontiki-org/kontiki-observer:0.2.0 \
  --config /config/kontiki-observer.yaml
```

From a checkout:

```bash
poetry run kontiki-observer --config config/kontiki-observer.yaml
```

License: Apache-2.0.
