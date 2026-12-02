from __future__ import annotations

import argparse
import os
from pathlib import Path

import uvicorn



def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Run the Dynno Customs local desktop backend.")
    parser.add_argument("--host", default="127.0.0.1", help="Host interface to bind.")
    parser.add_argument("--port", default=8100, type=int, help="Port to bind.")
    parser.add_argument(
        "--frontend-static-dir",
        default=None,
        help="Optional React build directory to serve from the backend.",
    )
    return parser.parse_args()


def main() -> None:
    args = parse_args()
    if args.frontend_static_dir:
        static_dir = Path(args.frontend_static_dir)
        if not (static_dir / "index.html").exists():
            raise SystemExit(f"Frontend static directory is missing index.html: {static_dir}")
        os.environ["DYNNO_FRONTEND_STATIC_DIR"] = str(static_dir)

    from dynno_customs_api.main import app

    uvicorn.run(
        app,
        host=args.host,
        port=args.port,
        factory=False,
        log_level="info",
    )


if __name__ == "__main__":
    main()
