# kontiki-service-template

GitHub template for one [Kontiki](https://github.com/kontiki-org/kontiki) service: one package, one image. This repository does not deploy a site.

Kontiki: `==2.4.0` in `pyproject.toml`.

## Create a service

On the template repository: **Use this template**, then **Create a new repository**. Name that repository after the service.

```bash
git clone <service-repository>
cd <service>
# Rename the example package, Poetry script, SERVICE_NAME,
# and Makefile PACKAGE as needed
make test
```

The shell service registers and exposes no RPC. Add business behaviour in the delegate and handlers. Integration tests use Behave and `kontiki.testing` (mock registry). A site / deployment Compose supplies the real mesh.

## Layout

```text
example/                Package (rename with the service)
tests/integration/      Behave features and steps
compose.yaml            LavinMQ for integration tests
Dockerfile              Image for this service
.github/workflows/      Publish image on version tag
```

## Commands

| Command | Effect |
|---|---|
| `make run-amqp` | LavinMQ on `127.0.0.1:5672`. |
| `make down-amqp` | Stop the Compose project. |
| `make test` | Behave (starts LavinMQ if there are features). No feature file: success. |
| `make publish` | Tags and pushes the version from `pyproject.toml`; Actions publishes `ghcr.io/<owner>/<poetry-name>:<version>`. Bump first with `poetry version x.y.z`. |
| `make fmt` | isort, then Black. |
| `make lint` | flake8. |
| `make check` | `fmt`, then `lint`. |

The image does not choose the broker URL. A site Compose passes `--config` and mounts mesh YAML (`amqp://guest:guest@lavinmq/`).

## Tests and format

Features live in `tests/integration/`. Steps use `kontiki.testing`. Writing rules: `AGENTS.md`. Do not start a real ServiceRegistry for Behave.

Black and isort (line length 88, isort profile `black`) and flake8 (`max-line-length` 88, `E203` ignored) are configured in `pyproject.toml` / `setup.cfg`.
