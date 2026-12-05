# kontiki-observer

[Kontiki](https://github.com/kontiki-org/kontiki) service: mesh readings via `kontiki-ai`, report journal, and notes memory. One replica, one SQLite file. Contract detail: [`observer-service.md`](observer-service.md). TUI product: [`activity-analysis.md`](activity-analysis.md).

Kontiki version is pinned in `pyproject.toml`.

## Flow

A reading starts from the **cron** (`auto`) or the **`analyze`** RPC (`manual`).

```text
cron / analyze
      │
      ▼
open_session(peer="ai")
      │  prompt + input (scope, notes, window…)
      │  ai.run.requested  (ref = run id)
      ▼
kontiki-ai  (ops profile, in_session)
      │  RPC census / flows / get_notes / …
      │
      ├─ ai.run.completed  →  complete
      │                         │
      │                         ├─ validate synthesis + observations
      │                         ├─ if auto: NoteDraft.apply_edits
      │                         ├─ Runs.ready  (report)
      │                         └─ if auto: Notes.replace
      │
      └─ ai.run.failed     →  Runs.fail
```

- **`auto`** — whole mesh, period since the last ready auto run; may rewrite **notes**.
- **`manual`** — one scope + window; stores the **report** only (no note edits).

The run `ref` must still be `pending` when the terminal arrives (otherwise ignore: expire, duplicate completed, etc.).

Persistence (one SQLite connection):

```text
Store
  ├─ runs   reading journal (pending → ready | failed)
  └─ notes  living memory (established / hypotheses per scope)
```

The TUI recognizes the service by `list_reports`, `get_report`, and `get_notes`.

## Layout

```text
kontiki_observer/
  service.py           RPC, cron, in_session handlers
  journal/
    store.py           SQLite connection
    runs.py            runs table
    notes.py           notes table + NoteDraft
    delegate.py        open_run / complete / fail
  registry/
    delegate.py        bounded ServiceRegistry reads
tests/integration/     Behave
```

## Configuration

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

Broker and peers (`ai: kontiki-ai`) come from site `--config` files, not from the image.

## Commands

| Command | Effect |
|---|---|
| `make run-amqp` | LavinMQ on `127.0.0.1:5672`. |
| `make down-amqp` | Stop the Compose project. |
| `make test` | Behave (starts LavinMQ if there are features). |
| `make publish` | Tag/push version from `pyproject.toml`; Actions publishes the image. |
| `make fmt` | isort, then Black. |
| `make lint` | flake8. |
| `make check` | `fmt`, then `lint`. |

## Tests

Features live in `tests/integration/`. Steps use `kontiki.testing`. Writing rules: `AGENTS.md`. Do not start a real ServiceRegistry for Behave.
