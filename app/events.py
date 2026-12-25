# Copyright (c) 2026 Kayode Okosi. Licensed under the MIT License - see LICENSE.
"""Events on a Valkey (Redis-compatible) stream - a light, free stand-in for Kafka (for example the free Aiven for Valkey service).

Set STREAM_URL to the service URI, e.g. rediss://default:PASSWORD@my-events.aivencloud.com:12345
Without it, publish() does nothing. worker/consumer.py reads the stream with a consumer group, like a Kafka consumer.
"""
import json
import logging
import time

from .config import env

log = logging.getLogger("events")
STREAM = env("STREAM_NAME", "quarterly-earnings-summarizer:events")
_conn = None


def _url() -> str:
    u = env("STREAM_URL").strip()
    return "" if u.lower() in ("", "none") else u


def backend() -> str:
    return "valkey-stream" if _url() else "off"


def connection():
    global _conn
    if _conn is None:
        import redis  # imported here so the app and its tests run without the driver when events are off
        _conn = redis.from_url(_url(), decode_responses=True, socket_timeout=5)
    return _conn


def publish(kind: str, data: dict) -> bool:
    if not _url():
        return False
    try:
        connection().xadd(STREAM, {"kind": kind, "data": json.dumps(data), "at": str(time.time())}, maxlen=10000, approximate=True)
        return True
    except Exception as e:  # events are optional: never fail the request because of them
        log.warning("event publish failed: %s", e)
        return False
