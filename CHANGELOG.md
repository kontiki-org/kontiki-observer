# Changelog

## [0.2.0] - 2026-12-05

First public release. Requires Kontiki `==2.7.0`.

Cron (`auto`) and RPC `analyze` (`manual`) open a session to `kontiki-ai`, store
reports in SQLite, and apply note edits only on successful auto runs. Exposes
bounded Registry reads as tools and journal RPCs for KontikiTUI AI Reports.
