"""
Frappe lifecycle hook: after_build.

Runs `npm run build` for the Next.js frontend when `bench build` is invoked
in a production context.

In development, Next.js runs via `npm run dev` — no build needed.
The build is gated behind NEXTJS_BUILD=1 so it doesn't slow down
routine `bench build` calls during development.

Usage:
    # Production deploy
    NEXTJS_BUILD=1 bench build

    # Skip even in production (CI asset-only builds)
    SKIP_NEXTJS_BUILD=1 bench build
"""

import os
import shutil
import subprocess
import traceback

from next_js.setup import _frontend_path, _log


def after_build() -> None:
    if os.environ.get("SKIP_NEXTJS_BUILD"):
        _log("SKIP_NEXTJS_BUILD set — skipping Next.js build")
        return

    if not os.environ.get("NEXTJS_BUILD"):
        _log(
            "NEXTJS_BUILD not set — skipping Next.js build "
            "(set NEXTJS_BUILD=1 when deploying to production)"
        )
        return

    npm = shutil.which("npm")
    if not npm:
        raise RuntimeError(
            "[next_js] npm not found in PATH — cannot run Next.js build"
        )

    frontend = _frontend_path()
    if not frontend:
        raise RuntimeError(
            "[next_js] No frontend directory with package.json found — cannot build"
        )

    node_modules = os.path.join(frontend, "node_modules")
    if not os.path.isdir(node_modules):
        _log("node_modules missing — running npm install first ...")
        install = subprocess.run([npm, "install"], cwd=frontend, timeout=300)
        if install.returncode != 0:
            raise RuntimeError(
                f"[next_js] npm install failed with exit {install.returncode}"
            )

    _log(f"Running npm run build in {frontend} ...")
    try:
        result = subprocess.run(
            [npm, "run", "build"],
            cwd=frontend,
            timeout=600,
            check=False,
        )
    except subprocess.TimeoutExpired:
        raise RuntimeError(
            "[next_js] npm run build timed out after 10 minutes"
        ) from None
    except Exception:
        raise RuntimeError(
            f"[next_js] Unexpected error during Next.js build:\n{traceback.format_exc()}"
        ) from None

    if result.returncode != 0:
        raise RuntimeError(
            f"[next_js] npm run build failed with exit {result.returncode}. "
            "Check the output above."
        )

    _log("npm run build complete")
