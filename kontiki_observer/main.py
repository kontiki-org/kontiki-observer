from kontiki.runner import cli

from kontiki_observer.service import Service


def run():
    cli.run(
        Service,
        "Mesh readings and briefs.",
        version="0.1.0",
    )


if __name__ == "__main__":
    run()
