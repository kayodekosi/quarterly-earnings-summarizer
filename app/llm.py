# Copyright (c) 2026 Kayode Okosi. Licensed under the MIT License - see LICENSE.
"""Minimal client for any OpenAI-compatible chat endpoint (vLLM, OpenRouter, OpenAI, Azure OpenAI with a compatible gateway)."""
import httpx


class LLMClient:
    def __init__(self, base_url: str, api_key: str, model: str, timeout: float = 60.0):
        self.base_url = base_url.rstrip("/")
        self.api_key = api_key
        self.model = model
        self.timeout = timeout

    def chat(self, system: str, user: str) -> str:
        headers = {"content-type": "application/json"}
        if self.api_key:
            headers["authorization"] = "Bearer " + self.api_key
        body = {"model": self.model, "temperature": 0.2, "messages": [{"role": "system", "content": system}, {"role": "user", "content": user}]}
        r = httpx.post(self.base_url + "/chat/completions", json=body, headers=headers, timeout=self.timeout)
        r.raise_for_status()
        return r.json()["choices"][0]["message"]["content"]
