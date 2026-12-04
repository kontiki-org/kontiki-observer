from kontiki.runner import cli

from example.service import Service


def run():
    cli.run(
        Service,
        "Kontiki service example.",
        version="0.1.0",
    )


if __name__ == "__main__":
    run()
