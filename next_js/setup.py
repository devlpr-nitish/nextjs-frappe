"""
Frappe lifecycle hooks: after_install, after_migrate.

Each step is independent — a failure in one does not block the others.
Every step is idempotent and safe to call multiple times.
"""

import json
import os
import shutil
import subprocess
import traceback

import frappe

_APP_NAME = "next_js"
_NEXTJS_DEFAULT_PORT = 3000
_FRONTEND_CANDIDATES = ("frontend",)


# ---------------------------------------------------------------------------
# Internal helpers
# ---------------------------------------------------------------------------

def _log(msg: str, level: str = "info") -> None:
    print(f"[next_js] {msg}")
    try:
        frappe.logger(_APP_NAME, allow_site=True).__getattribute__(level)(f"[next_js] {msg}")
    except Exception:
        pass


def _app_root() -> str:
    """Absolute path to apps/next_js/"""
    return os.path.abspath(os.path.join(frappe.get_app_path(_APP_NAME), ".."))


def _bench_root() -> str:
    """Absolute path to the bench root (three levels up from the Python package)."""
    return os.path.abspath(os.path.join(frappe.get_app_path(_APP_NAME), "..", "..", ".."))


def _frontend_path() -> str | None:
    """
    Return the absolute path to the Next.js frontend directory, or None.

    Checks known names first, then falls back to auto-detection (any subdir
    with a package.json that is not the Python package itself).
    """
    app_root = _app_root()

    for name in _FRONTEND_CANDIDATES:
        p = os.path.join(app_root, name)
        if os.path.isdir(p) and os.path.isfile(os.path.join(p, "package.json")):
            return p

    try:
        for name in sorted(os.listdir(app_root)):
            if name in (_APP_NAME, ".git", "node_modules"):
                continue
            p = os.path.join(app_root, name)
            if os.path.isdir(p) and os.path.isfile(os.path.join(p, "package.json")):
                return p
    except OSError:
        pass

    return None


# ---------------------------------------------------------------------------
# Step 1 — site_config.json
# ---------------------------------------------------------------------------

def _patch_site_config() -> None:
    """
    Ensure site_config.json has:
      - nextjs_url        (where the Next.js dev/prod server listens)
      - allowed_referrers (Frappe's own URL, for CSRF bypass on same-host requests)

    Only writes keys that are missing. Never overwrites existing values.
    """
    try:
        config_path = os.path.join(frappe.get_site_path(), "site_config.json")

        try:
            with open(config_path) as f:
                cfg = json.load(f)
        except FileNotFoundError:
            _log("site_config.json not found — skipping", "warning")
            return
        except json.JSONDecodeError as exc:
            _log(f"site_config.json is not valid JSON: {exc}", "warning")
            return

        changed = False

        if "nextjs_url" not in cfg:
            cfg["nextjs_url"] = f"http://localhost:{_NEXTJS_DEFAULT_PORT}"
            changed = True
            _log(f"site_config: set nextjs_url = http://localhost:{_NEXTJS_DEFAULT_PORT}")

        # frappe.conf is site_config + common_site_config merged
        frappe_port = frappe.conf.get("webserver_port") or 8000
        frappe_url = f"http://localhost:{frappe_port}"
        referrers: list = list(cfg.get("allowed_referrers") or [])
        if frappe_url not in referrers:
            referrers.append(frappe_url)
            cfg["allowed_referrers"] = referrers
            changed = True
            _log(f"site_config: added {frappe_url} to allowed_referrers")

        if not changed:
            _log("site_config.json already up-to-date")
            return

        try:
            with open(config_path, "w") as f:
                json.dump(cfg, f, indent=1)
                f.write("\n")
            _log("site_config.json updated")
        except OSError as exc:
            _log(f"Could not write site_config.json: {exc}", "error")

    except Exception:
        _log(f"_patch_site_config failed:\n{traceback.format_exc()}", "error")


# ---------------------------------------------------------------------------
# Step 2 — npm install
# ---------------------------------------------------------------------------

def _npm_install() -> None:
    """
    Run `npm install` inside the frontend directory if node_modules is absent.

    Skips gracefully when:
      - npm is not in PATH
      - the frontend directory does not exist
      - node_modules already exists
    """
    try:
        npm = shutil.which("npm")
        if not npm:
            _log("npm not found in PATH — skipping npm install", "warning")
            return

        frontend = _frontend_path()
        if not frontend:
            _log("No frontend directory with package.json found — skipping npm install", "warning")
            return

        node_modules = os.path.join(frontend, "node_modules")
        if os.path.isdir(node_modules):
            _log("node_modules already present — skipping npm install")
            return

        _log(f"Running npm install in {frontend} ...")
        result = subprocess.run(
            [npm, "install"],
            cwd=frontend,
            capture_output=True,
            text=True,
            timeout=300,
        )
        if result.returncode == 0:
            _log("npm install complete")
        else:
            _log(
                f"npm install failed (exit {result.returncode}):\n{result.stderr.strip()}",
                "error",
            )

    except subprocess.TimeoutExpired:
        _log("npm install timed out after 5 minutes", "error")
    except Exception:
        _log(f"_npm_install failed:\n{traceback.format_exc()}", "error")


# ---------------------------------------------------------------------------
# Step 3a — Procfile (development)
# ---------------------------------------------------------------------------

def _patch_procfile() -> None:
    """
    Add a `nextjs` line to the bench Procfile if not already present.

    Only relevant in development (bench start uses Procfile / honcho).
    Skips safely if the Procfile is missing or the entry already exists.
    """
    try:
        bench = _bench_root()
        procfile_path = os.path.join(bench, "Procfile")

        if not os.path.isfile(procfile_path):
            _log("Procfile not found — skipping Procfile patch")
            return

        with open(procfile_path) as f:
            content = f.read()

        if "nextjs:" in content:
            _log("Procfile already has nextjs entry — skipping")
            return

        frontend = _frontend_path()
        if not frontend:
            _log("No frontend dir found — cannot add Procfile entry", "warning")
            return

        try:
            rel_frontend = os.path.relpath(frontend, bench)
        except ValueError:
            rel_frontend = frontend

        entry = (
            f"\nnextjs: cd {rel_frontend} && npm run dev -- --port {_NEXTJS_DEFAULT_PORT}\n"
        )
        with open(procfile_path, "a") as f:
            f.write(entry)

        _log(f"Procfile: added nextjs entry (cd {rel_frontend})")

    except Exception:
        _log(f"_patch_procfile failed:\n{traceback.format_exc()}", "error")


# ---------------------------------------------------------------------------
# Step 3b — supervisor config (production)
# ---------------------------------------------------------------------------

def _patch_supervisor() -> None:
    """
    Write a supervisor program config for the Next.js process.

    In production, Frappe runs under supervisor rather than honcho, so
    `bench start` and the Procfile are not used.  This config lets
    supervisord manage the Next.js process alongside Frappe workers.

    After install, the operator must run once:
        supervisorctl reread && supervisorctl update

    Skips safely if the config file already exists (idempotent).
    """
    try:
        bench = _bench_root()
        config_dir = os.path.join(bench, "config", "supervisor.d")

        try:
            os.makedirs(config_dir, exist_ok=True)
        except OSError:
            pass  # might not exist in dev bench — that's fine

        conf_path = os.path.join(config_dir, "nextjs.conf")
        if os.path.isfile(conf_path):
            _log("supervisor config already exists — skipping")
            return

        frontend = _frontend_path()
        if not frontend:
            _log("No frontend dir found — cannot write supervisor config", "warning")
            return

        node = shutil.which("node") or "node"
        next_bin = os.path.join(frontend, "node_modules", ".bin", "next")
        logs_dir = os.path.join(bench, "logs")
        os.makedirs(logs_dir, exist_ok=True)

        content = (
            "[program:nextjs]\n"
            f"command={node} {next_bin} start --port {_NEXTJS_DEFAULT_PORT}\n"
            f"directory={frontend}\n"
            "autostart=true\n"
            "autorestart=true\n"
            "stopasgroup=true\n"
            "killasgroup=true\n"
            f"stdout_logfile={logs_dir}/nextjs.log\n"
            f"stderr_logfile={logs_dir}/nextjs.error.log\n"
        )

        try:
            with open(conf_path, "w") as f:
                f.write(content)
            _log(f"Supervisor config written: {conf_path}")
            _log("Run: supervisorctl reread && supervisorctl update")
        except OSError as exc:
            _log(f"Could not write supervisor config: {exc}", "warning")

    except Exception:
        _log(f"_patch_supervisor failed:\n{traceback.format_exc()}", "error")


# ---------------------------------------------------------------------------
# Public hooks
# ---------------------------------------------------------------------------

def after_install() -> None:
    _log("Running after_install ...")
    _patch_site_config()
    _npm_install()
    _patch_procfile()
    _patch_supervisor()
    frappe.clear_cache()
    _log("after_install complete")


def after_migrate() -> None:
    # Only re-check site_config — no need to re-run npm install on every migrate.
    _log("Running after_migrate ...")
    _patch_site_config()
    _log("after_migrate complete")
