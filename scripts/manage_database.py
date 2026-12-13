"""Запуск PostgreSQL, создание схемы, запросы и выгрузка учебной базы."""
import argparse
from pathlib import Path
import shutil
import subprocess


PROJECT_DIR = Path(__file__).resolve().parent.parent


def docker_command():
    executable = shutil.which("docker")
    if executable is None:
        candidate = Path("C:/Program Files/Docker/Docker/resources/bin/docker.exe")
        if candidate.is_file():
            executable = str(candidate)
    if executable is None:
        raise FileNotFoundError("Не найден Docker. Установите и запустите Docker Desktop.")
    return [executable, "compose", "-f", str(PROJECT_DIR / "compose.yaml")]


def psql_command():
    return docker_command() + ["exec", "-T", "db", "psql", "-X", "-v",
        "ON_ERROR_STOP=1", "-U", "practice", "-d", "marketplace_practice"]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["start", "create", "show", "dump"])
    args = parser.parse_args()
    try:
        if args.action == "start":
            command = docker_command() + ["up", "-d", "--wait"]
        elif args.action == "create":
            # -1: схема и данные создаются в одной транзакции.
            # На существующей схеме CREATE TABLE вернет ошибку без перезаписи.
            command = psql_command() + ["-1", "-f", "/workspace/sql/schema.sql",
                                        "-f", "/workspace/sql/seed.sql"]
        elif args.action == "show":
            command = psql_command() + ["-f", "/workspace/sql/queries.sql"]
        else:
            command = docker_command() + ["exec", "-T", "db", "pg_dump", "-U",
                "practice", "--no-owner", "--no-acl", "--inserts", "marketplace_practice"]

        result = subprocess.run(command, capture_output=True)
        if result.returncode != 0:
            print(result.stderr.decode("utf-8", errors="replace"))
            return result.returncode
        if args.action == "dump":
            path = PROJECT_DIR / "output" / "marketplace_dump.sql"
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(result.stdout)
            print("Выгрузка сохранена:", path)
        elif args.action == "start":
            print("PostgreSQL запущен: localhost:55436, база marketplace_practice")
        else:
            print(result.stdout.decode("utf-8", errors="replace"))
        return 0
    except OSError as error:
        print("Ошибка:", error)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
