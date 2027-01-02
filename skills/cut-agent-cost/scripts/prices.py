"""The price of a model request, from LiteLLM's public price list.

``Prices.fetch()`` gets the list and ``cost`` prices one request, at what the
API would charge for it. A plan costs less.
"""

from __future__ import annotations

import json
import os
import re
import subprocess
import sys
from typing import NamedTuple

sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "..", "..", "core", "sessions"))
import adapter_lib as lib  # noqa: E402  # adapter_lib imports only after the sys.path line above
from read_logs import Log  # noqa: E402  # as above

URL = "https://raw.githubusercontent.com/BerriAI/litellm/main/model_prices_and_context_window.json"
TIME_LIMIT = 30  # seconds
MAKERS = ("", "gemini/", "xai/")  # the list puts a maker before some model ids
INPUT, WRITE, WRITE_1H, READ, OUTPUT = (
    "input_cost_per_token", "cache_creation_input_token_cost", "cache_creation_input_token_cost_above_1hr",
    "cache_read_input_token_cost", "output_cost_per_token")
ABOVE = re.compile(r"(.+)_above_(\d+)k_tokens")


class Rates(NamedTuple):
    """Dollars per token of each kind."""

    fresh: float
    write: float
    write_1h: float
    read: float
    output: float


class Paid(NamedTuple):
    """One request of a span of days, with its log, its place in it, and its
    dollars, or None for a model with no price."""

    log: Log
    index: int
    request: lib.Request
    usd: float | None


class Prices:
    def __init__(self, table: dict[str, dict]):
        self.table = table
        self.tiers: dict[str, dict[str, dict[int, float]] | None] = {}

    @classmethod
    def fetch(cls) -> Prices:
        got = subprocess.run(["curl", "-fsS", "--max-time", str(TIME_LIMIT), URL], capture_output=True, text=True)
        if got.returncode:
            why = got.stderr.strip().splitlines()
            sys.exit(f"stop: could not get the price list: {why[-1] if why else f'curl exit code {got.returncode}'}")
        try:
            return cls(json.loads(got.stdout))
        except ValueError:
            sys.exit("stop: could not get the price list: the answer is not JSON")

    def _tiers(self, model: str) -> dict[str, dict[int, float]] | None:
        """Each price of a model by the thousands of tokens a request must pass
        for it, 0 for the plain price, or None when the list lacks the model."""
        if model not in self.tiers:
            row = next((self.table[maker + model] for maker in MAKERS if maker + model in self.table), {})
            tiers: dict[str, dict[int, float]] = {}
            for key, price in row.items():
                above = ABOVE.fullmatch(key)
                if isinstance(price, (int, float)):
                    tiers.setdefault(above[1] if above else key, {})[int(above[2]) if above else 0] = price
            self.tiers[model] = tiers if INPUT in tiers else None
        return self.tiers[model]

    def rates(self, request: lib.Request) -> Rates | None:
        """What a request paid per token, or None for a model with no price."""
        tiers = self._tiers(request.model)
        if tiers is None:
            return None

        def rate(key: str, default: float) -> float:
            passed = [n for n in tiers.get(key, {}) if n == 0 or request.held > n * 1000]
            return tiers[key][max(passed)] if passed else default

        fresh = rate(INPUT, 0.0)
        write = rate(WRITE, fresh)
        return Rates(fresh, write, rate(WRITE_1H, write), rate(READ, fresh), rate(OUTPUT, 0.0))

    def span(self, request: lib.Request, low: float, high: float) -> float:
        """The dollars of the tokens from low to high of what the chat held, 0
        for a model with no price. What came from the cache lies first, at the
        read price, and the rest paid the average of what this request paid."""
        rates = self.rates(request)
        if rates is None:
            return 0.0
        cached = max(0.0, min(high, request.read) - low)
        return cached * rates.read + max(0.0, high - max(low, request.read)) * self.paid_rate(request, rates)

    @staticmethod
    def paid_rate(request: lib.Request, rates: Rates) -> float:
        """The average dollars per token a request paid for what it did not read from the cache."""
        tokens = request.held - request.read
        return tokens and (request.fresh * rates.fresh + request.write * rates.write + request.write_1h * rates.write_1h) / tokens

    def cost(self, request: lib.Request) -> float | None:
        """The dollars of a request, or None for a model with no price."""
        rates = self.rates(request)
        return rates and (request.fresh * rates.fresh + request.write * rates.write + request.write_1h * rates.write_1h
                          + request.read * rates.read + request.output * rates.output)
