"""Minimal single-shot scan launcher (no uvicorn import, no argparse).

Used to run/verify a clean one-process library scan.
"""

from __future__ import annotations

import asyncio

from app.scanner import scan

if __name__ == "__main__":
    print(asyncio.run(scan()))
