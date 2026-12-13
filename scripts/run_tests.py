"""Run Python, Java and PostgreSQL checks from the project root."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True
from manage_database import psql_command

ROOT = Path(__file__).resolve().parent.parent


def run(command, cwd=ROOT):
    subprocess.run([str(value) for value in command], cwd=cwd, check=True)


def java_checks(jdk):
    executable = "javac.exe" if os.name == "nt" else "javac"
    compiler = jdk / "bin" / executable if jdk else shutil.which("javac")
    if not compiler or not Path(compiler).is_file():
        raise RuntimeError("JDK not found. Set JAVA_HOME or pass --jdk PATH.")
    java = Path(compiler).parent / ("java.exe" if os.name == "nt" else "java")
    sources = sorted((ROOT / "java/src/main/java").glob("*.java"))
    test = ROOT / "java/src/test/java/MarketplaceTest.java"
    with tempfile.TemporaryDirectory(prefix="marketplace-java-") as build:
        run([compiler, "--release", "8", "-encoding", "UTF-8", "-d", build,
             *sources, test])
        for main_class in ("MarketplaceTest", "Main"):
            run([java, "-Dfile.encoding=UTF-8", "-cp", build, main_class])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--only", choices=("python", "java", "sql", "all"),
                        default="all")
    parser.add_argument("--jdk", type=Path, help="JDK 11 or newer")
    args = parser.parse_args()
    jdk = args.jdk
    if jdk is None and os.environ.get("JAVA_HOME"):
        jdk = Path(os.environ["JAVA_HOME"])
    try:
        if args.only in ("python", "all"):
            run([sys.executable, "-B", "-X", "utf8", "-m", "unittest",
                 "discover", "-s", "python", "-p", "test_*.py", "-v"])
        if args.only in ("java", "all"):
            java_checks(jdk)
        if args.only in ("sql", "all"):
            run(psql_command() + ["-f", "/workspace/sql/test_database.sql"])
    except (OSError, RuntimeError, subprocess.CalledProcessError) as error:
        print(str(error), file=sys.stderr)
        return 1
    print("All selected checks passed.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
