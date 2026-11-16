#!/usr/bin/env bash
exec python3 - <<'PY'
import asyncio
import sys

TARGETS = (
    ("7.150.3.126", 9900),
    ("7.150.4.158", 9901),
    ("7.150.5.113", 9902),
    ("7.150.3.91", 9903),
    ("7.150.4.198", 9904),
    ("7.150.1.80", 9905),
    ("7.150.3.7", 9906),
    ("7.150.0.176", 9907),
)


async def post(host: str, port: int, action: str) -> None:
    """Send the profile request without waiting for an HTTP response."""
    _, writer = await asyncio.wait_for(asyncio.open_connection(host, port), timeout=3)
    try:
        writer.write(
            f"POST /{action}_profile HTTP/1.1\r\n"
            f"Host: {host}:{port}\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".encode()
        )
        await writer.drain()
    finally:
        writer.close()
        await writer.wait_closed()


async def send_all(action: str) -> bool:
    """Send to all eight prefill endpoints concurrently and report send errors."""
    results = await asyncio.gather(
        *(post(host, port, action) for host, port in TARGETS),
        return_exceptions=True,
    )
    for (host, port), result in zip(TARGETS, results):
        if isinstance(result, Exception):
            print(f"{action}_profile {host}:{port}: {result!r}", file=sys.stderr)
    return any(isinstance(result, Exception) for result in results)


async def main() -> int:
    """Start all prefill profilers, wait 60 seconds, then send stop to all."""
    try:
        start_failed = await send_all("start")
        print("Prefill start requests sent; waiting 60s before stop.", flush=True)
        await asyncio.sleep(60)
    finally:
        stop_failed = await send_all("stop")
    return int(start_failed or stop_failed)


sys.exit(asyncio.run(main()))
PY
