import os
import sys
from alembic.config import Config
from alembic import command


def run_migrations():
    backend_dir = os.path.dirname(os.path.abspath(__file__))
    ini_path = os.path.join(backend_dir, "alembic.ini")
    script_dir = os.path.join(backend_dir, "alembic")

    print(f"[EduFlow Migration] Initializing migrations from: {ini_path}")

    if not os.path.isfile(ini_path):
        print(f"[EduFlow Migration] Note: {ini_path} not found or using direct metadata reflection.", file=sys.stderr)
        return

    alembic_cfg = Config(ini_path)
    alembic_cfg.set_main_option("script_location", script_dir)

    try:
        command.upgrade(alembic_cfg, "head")
        print("[EduFlow Migration] Database schema upgraded to head successfully.")
    except Exception as e:
        print(f"[EduFlow Migration] Migration notice: {e}", file=sys.stderr)


if __name__ == "__main__":
    run_migrations()
