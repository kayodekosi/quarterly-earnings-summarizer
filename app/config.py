# Copyright (c) 2026 Kayode Okosi. Licensed under the MIT License - see LICENSE.
"""Settings from environment variables; a value can also come from a Docker/Swarm secret file (/run/secrets/<name>)."""
import os
from pathlib import Path


def env(name: str, default: str = "") -> str:
    secret = Path("/run/secrets") / name.lower()
    if secret.is_file():
        return secret.read_text().strip()
    file_var = os.getenv(name + "_FILE")
    if file_var and Path(file_var).is_file():
        return Path(file_var).read_text().strip()
    return os.getenv(name, default)


def flag(name: str, default: bool = True) -> bool:
    return env(name, "true" if default else "false").strip().lower() in ("1", "true", "yes", "on")
