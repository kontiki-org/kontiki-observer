# Changelog

## [0.3.0] - 2026-12-06

`log` returns the lines of one flow (`_id`). `logs` returns the lines of a scope over `[since, until)`. Both read `app.logs.directory`, keep the last `app.logs.max_lines` lines, and set `truncated` when the cap drops some.

## [0.2.1] - 2026-12-06

RPC `flow` takes `_id`. `Messenger.call` reserves the keyword `flow_id` for the tracing header, so a tool call under that name reached the handler with an empty body and was recorded on the inspected flow.

Each run records `instructions` and `input` with `add_context` on the `analyze` or `auto` hop, so KontikiTUI can show them.

## [0.2.0] - 2026-12-05

First public release. Requires Kontiki `==2.7.0`.

Cron (`auto`) and RPC `analyze` (`manual`) open a session to `kontiki-ai`, store
reports in SQLite, and apply note edits only on successful auto runs. Exposes
bounded Registry reads as tools and journal RPCs for KontikiTUI AI Reports.
