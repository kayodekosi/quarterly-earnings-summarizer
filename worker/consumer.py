# Copyright (c) 2026 Kayode Okosi. Licensed under the MIT License - see LICENSE.
"""Reads the project's event stream with a consumer group (the Kafka consumer pattern) and handles each event.

Run: python -m worker.consumer      (in the swarm: the "worker" service, started when STREAM_URL is set)
"""
import json
import logging
import socket

from app.events import STREAM, _url, connection

log = logging.getLogger("worker")
logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
GROUP = "workers"


def handle(kind: str, data: dict) -> None:
    # Replace with the project's own steps (validate an upload, run the model, store results...)
    log.info("event %s %s", kind, data)


def main() -> None:
    if not _url():
        raise SystemExit("STREAM_URL is not set: nothing to consume.")
    r, me = connection(), socket.gethostname()
    try:
        r.xgroup_create(STREAM, GROUP, id="0", mkstream=True)
    except Exception as e:
        if "BUSYGROUP" not in str(e):
            raise
    log.info("consuming %s as %s/%s", STREAM, GROUP, me)
    while True:
        for _stream, items in r.xreadgroup(GROUP, me, {STREAM: ">"}, count=10, block=5000) or []:
            for msg_id, fields in items:
                try:
                    handle(fields.get("kind", ""), json.loads(fields.get("data", "{}")))
                    r.xack(STREAM, GROUP, msg_id)
                except Exception:
                    log.exception("event %s failed; it stays pending for a retry", msg_id)


if __name__ == "__main__":
    main()
