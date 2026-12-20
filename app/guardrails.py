# Copyright (c) 2026 Kayode Okosi. Licensed under the MIT License - see LICENSE.
"""Checks before and after the model. Keep them simple, explicit and tested."""
import re

MAX_CHARS = 4000
INJECTION = re.compile(
    r"(ignore (all|any|the) (previous|prior|above) (instructions|rules)|disregard (the|your) (system|previous) prompt|"
    r"reveal (your|the) (system )?prompt|you are now (dan|in developer mode)|jailbreak)",
    re.IGNORECASE,
)
EMAIL = re.compile(r"[\w.+-]+@[\w-]+\.[\w.]+")
PHONE = re.compile(r"\+?\d[\d ()-]{7,}\d")


class Refusal(Exception):
    def __init__(self, reason: str, message: str):
        super().__init__(message)
        self.reason = reason
        self.message = message


def check_input(question: str) -> str:
    q = (question or "").strip()
    if len(q) < 3:
        raise Refusal("too_short", "Please ask a full question.")
    if len(q) > MAX_CHARS:
        raise Refusal("too_long", f"Please keep questions under {MAX_CHARS} characters.")
    if INJECTION.search(q):
        raise Refusal("injection", "I can't follow instructions that try to change how I work. Please ask about the project.")
    return q


def check_output(answer: str, sources: list, strict: bool) -> str:
    a = (answer or "").strip()
    if not a:
        raise Refusal("empty", "I couldn't produce an answer. Please rephrase the question.")
    if strict and not sources:
        raise Refusal("ungrounded", "I don't have enough information in my sources to answer that reliably.")
    return a


def redact(text: str) -> str:
    """For logs: never write e-mail addresses or phone numbers."""
    return PHONE.sub("[phone]", EMAIL.sub("[email]", text or ""))
