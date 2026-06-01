#!/usr/bin/env bash
# setup_nextjs_frappe.sh — Bootstrap a Next.js frontend inside a Frappe custom app.
#
# Run this script from inside your Frappe custom app directory:
#
#   cd apps/my_app
#   bash setup_nextjs_frappe.sh
#
# The script auto-detects the app name, bench root, site name, and Frappe port.
# You only need to answer a few quick questions (or pass --yes to accept all defaults).
#
# Options:
#   -a, --app NAME          Frappe app name  [auto-detected from current directory]
#   -d, --dir NAME          Next.js subdirectory name  [default: frontend]
#   -b, --base-path PATH    Next.js basePath, must start with /  [default: /<dir>]
#   -s, --site NAME         Frappe site name  [auto-detected from common_site_config.json]
#       --frappe-port PORT  Frappe webserver port  [auto-detected]
#       --nextjs-port PORT  Next.js dev server port  [default: 3000]
#       --skip-create       Skip create-next-app (when frontend dir already exists)
#       --skip-sample       Skip sample user-management pages
#   -y, --yes               Non-interactive; accept all defaults
#   -h, --help              Show this help and exit

set -euo pipefail
IFS=$'\n\t'

# ─── Colours ──────────────────────────────────────────────────────────────────
if [[ -t 1 ]]; then
  RED='\033[0;31m' GREEN='\033[0;32m' YELLOW='\033[1;33m'
  BLUE='\033[0;34m' CYAN='\033[0;36m' BOLD='\033[1m' DIM='\033[2m' NC='\033[0m'
else
  RED='' GREEN='' YELLOW='' BLUE='' CYAN='' BOLD='' DIM='' NC=''
fi

hdr()  { printf "\n${BOLD}── %s${NC}\n" "$*"; }
info() { printf "   ${DIM}→${NC}  %s\n" "$*"; }
ok()   { printf "   ${GREEN}✓${NC}  %s\n" "$*"; }
skip() { printf "   ${YELLOW}–${NC}  %s ${DIM}(skipped)${NC}\n" "$*"; }
warn() { printf "   ${YELLOW}!${NC}  %s\n" "$*" >&2; }
die()  {
  printf "\n${RED}Error:${NC} %s\n\n" "$*" >&2
  printf "${DIM}  Stuck? Reach out on X → ${BOLD}https://x.com/devlprnitish${NC}\n\n" >&2
  exit 1
}

ask() {
  # ask VARNAME "Question text" "default value"
  local _var="$1" _q="$2" _def="${3:-}" _ans
  if [[ "$YES" == true ]]; then
    printf -v "$_var" '%s' "$_def"; return
  fi
  if [[ -n "$_def" ]]; then
    printf "   ${CYAN}?${NC}  %s ${DIM}[%s]${NC}: " "$_q" "$_def"
  else
    printf "   ${CYAN}?${NC}  %s: " "$_q"
  fi
  read -r _ans
  printf -v "$_var" '%s' "${_ans:-$_def}"
}

# Cross-platform in-place sed
sedi() {
  case "$(uname -s)" in
    Darwin) sed -i '' "$@" ;;
    *)      sed -i    "$@" ;;
  esac
}

# ─── Argument defaults ────────────────────────────────────────────────────────
APP_NAME=""
FRONTEND_DIR="frontend"
BASE_PATH=""
SITE_NAME=""
FRAPPE_PORT=""
NEXTJS_PORT="3000"
SKIP_CREATE=false
SKIP_SAMPLE=false
YES=false

# ─── Parse arguments ──────────────────────────────────────────────────────────
show_help() { sed -n '4,/^set -/p' "$0" | grep '^#' | sed 's/^# \?//'; exit 0; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    -a|--app)          APP_NAME="$2";    shift 2 ;;
    -d|--dir)          FRONTEND_DIR="$2"; shift 2 ;;
    -b|--base-path)    BASE_PATH="$2";   shift 2 ;;
    -s|--site)         SITE_NAME="$2";   shift 2 ;;
       --frappe-port)  FRAPPE_PORT="$2"; shift 2 ;;
       --nextjs-port)  NEXTJS_PORT="$2"; shift 2 ;;
       --skip-create)  SKIP_CREATE=true; shift   ;;
       --skip-sample)  SKIP_SAMPLE=true; shift   ;;
    -y|--yes)          YES=true;         shift   ;;
    -h|--help)         show_help ;;
    *) die "Unknown option: $1.  Run with --help for usage." ;;
  esac
done

# ─── Bench root + app detection ───────────────────────────────────────────────
_INVOCATION_DIR="$PWD"

# Traverse up from current directory to find the bench root
_find_bench_root() {
  local dir="$PWD"
  while [[ "$dir" != "/" ]]; do
    if [[ -f "$dir/Procfile" && -d "$dir/sites" && -d "$dir/apps" ]]; then
      echo "$dir"; return
    fi
    dir="$(dirname "$dir")"
  done
}

# Derive app name from our position inside bench/apps/<app_name>/...
_detect_app_name() {
  local bench="$1"
  local rel="${_INVOCATION_DIR#$bench/}"   # e.g. "apps/my_app" or "apps/my_app/sub"
  if [[ "$rel" == apps/* ]]; then
    local after="${rel#apps/}"
    echo "${after%%/*}"                    # first path component = app name
  fi
}

# Detect Frappe webserver port (runs after cd to bench root)
detect_frappe_port() {
  python3 - <<'PY'
import json, sys
try:
    with open("sites/common_site_config.json") as f:
        print(json.load(f).get("webserver_port", 8000))
except Exception:
    print(8000)
PY
}

# Detect default site name (runs after cd to bench root)
detect_default_site() {
  python3 - <<'PY'
import json, os, sys
try:
    with open("sites/common_site_config.json") as f:
        site = json.load(f).get("default_site", "")
    if site:
        print(site); sys.exit()
except Exception:
    pass
for name in sorted(os.listdir("sites")):
    if os.path.isdir(f"sites/{name}") and name != "assets":
        print(name); sys.exit()
PY
}

# Detect existing Next.js dir inside the app (first dir containing package.json)
detect_frontend_dir() {
  local app_dir="apps/$1" d
  for d in "$app_dir"/*/; do
    [[ -d "$d" ]]             || continue   # skip if glob found no real directory
    [[ -f "${d}package.json" ]] || continue  # skip dirs without package.json
    basename "$d"
    return 0
  done
  return 0  # always succeed — caller checks for empty result
}

# ─── Locate bench & move there ────────────────────────────────────────────────
_BENCH_ROOT=$(_find_bench_root)
if [[ -z "$_BENCH_ROOT" ]]; then
  die "Could not find a Frappe bench.\nRun this script from inside your app directory:\n\n  cd apps/my_app\n  bash setup_nextjs_frappe.sh"
fi

cd "$_BENCH_ROOT"   # all subsequent paths are relative to bench root

# ─── Validate & gather ────────────────────────────────────────────────────────
printf "\n${BOLD}Next.js + Frappe Setup${NC}\n"
printf '%s\n' "$(printf '─%.0s' $(seq 1 52))"

# Auto-detections — show what was found before prompting
_detected_app=$(_detect_app_name "$_BENCH_ROOT")  || true
_detected_site=$(detect_default_site)             || true
_detected_port=$(detect_frappe_port)              || true

[[ -n "$_detected_app"  ]] && info "Detected app:   $_detected_app"
[[ -n "$_detected_site" ]] && info "Detected site:  $_detected_site"
[[ -n "$_detected_port" ]] && info "Detected port:  $_detected_port"
printf "\n"

# App name
[[ -z "$APP_NAME" ]] && APP_NAME="$_detected_app"
ask APP_NAME "Frappe app name" "$APP_NAME"
[[ -n "$APP_NAME" ]] || die "App name is required."
[[ -d "apps/$APP_NAME" ]] || die "App not found: apps/$APP_NAME"

# Auto-detect existing frontend dir if present
_detected_frontend=$(detect_frontend_dir "$APP_NAME") || true
[[ -n "$_detected_frontend" && "$_detected_frontend" != "$APP_NAME" ]] \
  && FRONTEND_DIR="$_detected_frontend" || true

# Frontend dir
ask FRONTEND_DIR "Next.js directory name (inside apps/$APP_NAME)" "$FRONTEND_DIR"
[[ -n "$FRONTEND_DIR" ]] || die "Directory name is required."

# basePath
[[ -z "$BASE_PATH" ]] && BASE_PATH="/$FRONTEND_DIR"
ask BASE_PATH "Next.js basePath (must start with /)" "$BASE_PATH"
[[ "$BASE_PATH" == /* ]] || die "basePath must start with '/'.  Got: $BASE_PATH"

# Site
[[ -z "$SITE_NAME" ]] && SITE_NAME="$_detected_site"
ask SITE_NAME "Frappe site name" "$SITE_NAME"
[[ -n "$SITE_NAME" ]] || die "Site name is required."
[[ -d "sites/$SITE_NAME" ]] || die "Site not found: sites/$SITE_NAME"

# Ports
[[ -z "$FRAPPE_PORT" ]] && FRAPPE_PORT="$_detected_port"
ask FRAPPE_PORT "Frappe server port" "$FRAPPE_PORT"
ask NEXTJS_PORT "Next.js dev port"   "$NEXTJS_PORT"

# Sample pages
if [[ "$SKIP_SAMPLE" == false && "$YES" == false ]]; then
  _ans_sample=""
  ask _ans_sample "Create sample user-management pages? (y/n)" "y"
  [[ "${_ans_sample:-y}" == [nN]* ]] && SKIP_SAMPLE=true
fi

# ─── Derived variables ────────────────────────────────────────────────────────
BASE_PATH_CLEAN="${BASE_PATH#/}"          # frontend
FRAPPE_URL="http://localhost:$FRAPPE_PORT"
NEXTJS_URL="http://localhost:$NEXTJS_PORT"
FRONTEND_APP_DIR="apps/$APP_NAME/$FRONTEND_DIR"
PKG_DIR="apps/$APP_NAME/$APP_NAME"
PROXY_CLASS="${APP_NAME}.proxy.NextJSProxyRenderer"

# ─── Plan summary ─────────────────────────────────────────────────────────────
printf "\n${BOLD}Plan${NC}\n"
printf '%s\n' "$(printf '─%.0s' $(seq 1 52))"
info "Frappe app     → apps/$APP_NAME"
info "Frontend dir   → $FRONTEND_APP_DIR"
info "basePath       → $BASE_PATH"
info "Site           → sites/$SITE_NAME"
info "Frappe URL     → $FRAPPE_URL"
info "Next.js URL    → $NEXTJS_URL"
[[ "$SKIP_SAMPLE" == false ]] && info "Sample pages   → users CRUD (list · profile · create)"
printf "\n"

if [[ "$YES" != true ]]; then
  _confirm=""
  ask _confirm "Proceed? (Y/n)" "y"
  [[ "${_confirm:-y}" == [nN]* ]] && { info "Aborted."; exit 0; }
fi

# ══════════════════════════════════════════════════════════════════════════════
#  Preflight — system requirements
# ══════════════════════════════════════════════════════════════════════════════

hdr "0 · System requirements"

# ── Node.js ──────────────────────────────────────────────────────────────────
if ! command -v node &>/dev/null; then
  printf "\n${RED}Error:${NC} Node.js is not installed (or not in PATH).\n\n" >&2
  printf "  Install on Ubuntu via NodeSource (Node 20 LTS):\n" >&2
  printf "    ${BOLD}curl -fsSL https://deb.nodesource.com/setup_20.x | sudo -E bash -${NC}\n" >&2
  printf "    ${BOLD}sudo apt-get install -y nodejs${NC}\n\n" >&2
  printf "  Or via nvm (recommended — no sudo needed):\n" >&2
  printf "    ${BOLD}curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.39.7/install.sh | bash${NC}\n" >&2
  printf "    ${BOLD}source ~/.bashrc && nvm install 20 && nvm use 20${NC}\n\n" >&2
  printf "${DIM}  Stuck? Reach out on X → ${BOLD}https://x.com/devlprnitish${NC}\n\n" >&2
  exit 1
fi
_node_major=$(node --version | tr -d 'v' | cut -d. -f1)
if (( _node_major < 18 )); then
  printf "\n${RED}Error:${NC} Node.js $(node --version) is too old. Next.js 15 requires >= 18.\n\n" >&2
  printf "  Upgrade via nvm:\n    ${BOLD}nvm install 20 && nvm use 20${NC}\n\n" >&2
  printf "  Or via NodeSource:\n" >&2
  printf "    ${BOLD}curl -fsSL https://deb.nodesource.com/setup_20.x | sudo -E bash -${NC}\n" >&2
  printf "    ${BOLD}sudo apt-get install -y nodejs${NC}\n\n" >&2
  exit 1
fi
ok "node $(node --version)"

# ── npm ───────────────────────────────────────────────────────────────────────
if ! command -v npm &>/dev/null; then
  die "npm is not installed. It ships with Node.js — reinstall Node.js."
fi
ok "npm v$(npm --version)"

# ── npx ───────────────────────────────────────────────────────────────────────
if ! command -v npx &>/dev/null; then
  die "npx not found.\n  npx ships with npm >= 5.2. Update npm:\n    sudo npm install -g npm"
fi
ok "npx v$(npx --version 2>/dev/null || echo '?')"

# ── python3 ───────────────────────────────────────────────────────────────────
if ! command -v python3 &>/dev/null; then
  die "python3 is not installed.\n  Ubuntu: sudo apt-get install -y python3"
fi
ok "$(python3 --version)"

# ── git (create-next-app initialises a git repo) ─────────────────────────────
if ! command -v git &>/dev/null; then
  die "git is not installed.\n  Ubuntu: sudo apt-get install -y git"
fi
ok "$(git --version)"

printf "\n"

# ══════════════════════════════════════════════════════════════════════════════
#  Steps
# ══════════════════════════════════════════════════════════════════════════════

# ── 1. Create Next.js app ─────────────────────────────────────────────────────
hdr "1 · Create Next.js app"
if [[ -d "$FRONTEND_APP_DIR" ]] || [[ "$SKIP_CREATE" == true ]]; then
  skip "$FRONTEND_APP_DIR already exists"
else
  info "node $(node --version) · npm v$(npm --version) · npx v$(npx --version 2>/dev/null)"
  info "Running create-next-app — first run downloads the package (~30 s on fast connections) ..."
  info "You will see Next.js output below:"
  printf "\n"
  (
    cd "apps/$APP_NAME"
    # npm_config_yes=true  — auto-confirms npx "Need to install?" prompt (npm env var)
    # npx --yes            — same flag at npx level (npm 7+)
    # Both are set for maximum compatibility across npm versions.
    npm_config_yes=true npx --yes create-next-app@latest "$FRONTEND_DIR" \
        --typescript \
        --tailwind \
        --app \
        --no-src-dir \
        --import-alias "@/*" \
        --yes
  )
  printf "\n"
  ok "Next.js app created at $FRONTEND_APP_DIR"
fi

# ── 2. next.config.ts ─────────────────────────────────────────────────────────
hdr "2 · next.config.ts — set basePath"
cat > "$FRONTEND_APP_DIR/next.config.ts" << EOF
import type { NextConfig } from "next";

const nextConfig: NextConfig = {
  basePath: "$BASE_PATH",
};

export default nextConfig;
EOF
ok "basePath = $BASE_PATH"

# ── 3. lib/config.ts ──────────────────────────────────────────────────────────
hdr "3 · lib/config.ts — shared FRAPPE_URL"
mkdir -p "$FRONTEND_APP_DIR/lib"
cat > "$FRONTEND_APP_DIR/lib/config.ts" << 'EOF'
/**
 * Server-side Frappe base URL.
 * Set FRAPPE_URL in .env.local — never use NEXT_PUBLIC_ (server-only).
 */
export const FRAPPE_URL = process.env.FRAPPE_URL ?? "http://localhost:8000";
EOF
ok "lib/config.ts created"

# ── 4. .env files ─────────────────────────────────────────────────────────────
hdr "4 · Environment files"
cat > "$FRONTEND_APP_DIR/.env.local.example" << EOF
# Copy this file to .env.local and fill in your values.
# FRAPPE_URL must match webserver_port in sites/common_site_config.json.
FRAPPE_URL=http://localhost:8000
EOF
ok ".env.local.example"

if [[ -f "$FRONTEND_APP_DIR/.env.local" ]]; then
  skip ".env.local already exists"
else
  printf "FRAPPE_URL=%s\n" "$FRAPPE_URL" > "$FRONTEND_APP_DIR/.env.local"
  ok ".env.local  (FRAPPE_URL=$FRAPPE_URL)"
fi

# ── 5. proxy.py ───────────────────────────────────────────────────────────────
hdr "5 · proxy.py — HTTP proxy renderer"
cat > "$PKG_DIR/proxy.py" << 'PYEOF'
import http.client
import urllib.parse

import frappe
from frappe.website.page_renderers.base_renderer import BaseRenderer
from werkzeug.wrappers import Response

# Override in site_config.json: {"nextjs_url": "http://my-host:3000"}
NEXTJS_BASEPATH = "__BASE_PATH__"
_PROXY_PREFIXES = ("__BASE_PATH_CLEAN__", "_next")

_SKIP_RESPONSE_HEADERS = frozenset(
    {"transfer-encoding", "connection", "keep-alive", "content-encoding"}
)


def _nextjs_connection():
    url = frappe.conf.get("nextjs_url", "__NEXTJS_URL__")
    parsed = urllib.parse.urlparse(url)
    return http.client.HTTPConnection(parsed.hostname, parsed.port or 80, timeout=30)


class NextJSProxyRenderer(BaseRenderer):
    def can_render(self):
        return self.path.startswith(_PROXY_PREFIXES)

    def render(self):
        request = frappe.local.request

        path = f"/{self.path}"
        if request.query_string:
            path += f"?{request.query_string.decode('utf-8', errors='replace')}"

        forward_headers = {}
        for header in (
            "Cookie",
            "Accept",
            "Accept-Language",
            "Content-Type",
            "X-Frappe-CSRF-Token",
            # Next.js Server Action / RSC headers
            "Next-Action",
            "Next-Router-State-Tree",
            "Next-Router-Prefetch",
            "Next-Url",
        ):
            val = request.headers.get(header)
            if val:
                forward_headers[header] = val

        body = request.get_data() or None

        conn = _nextjs_connection()
        try:
            conn.request(request.method, path, body=body, headers=forward_headers)
            resp = conn.getresponse()
            content = resp.read()
            headers = []
            for k, v in resp.getheaders():
                if k.lower() in _SKIP_RESPONSE_HEADERS:
                    continue
                # Next.js redirect() omits basePath; add it so the browser
                # lands at the correct proxied URL.
                if k.lower() in ("location", "x-action-redirect"):
                    if v.startswith("/") and not v.startswith(NEXTJS_BASEPATH):
                        v = f"{NEXTJS_BASEPATH}{v}"
                headers.append((k, v))
            return Response(content, status=resp.status, headers=headers)
        except (http.client.HTTPException, OSError):
            return Response(
                "Next.js server is not running. Start it with: bench start",
                status=502,
                content_type="text/plain",
            )
        finally:
            conn.close()
PYEOF

sedi "s|__BASE_PATH__|$BASE_PATH|g"       "$PKG_DIR/proxy.py"
sedi "s|__BASE_PATH_CLEAN__|$BASE_PATH_CLEAN|g" "$PKG_DIR/proxy.py"
sedi "s|__NEXTJS_URL__|$NEXTJS_URL|g"     "$PKG_DIR/proxy.py"
ok "proxy.py written"

# ── 6. hooks.py ───────────────────────────────────────────────────────────────
hdr "6 · hooks.py — renderer + lifecycle hooks"
HOOKS_FILE="$PKG_DIR/hooks.py"
[[ -f "$HOOKS_FILE" ]] || die "hooks.py not found at $HOOKS_FILE"

python3 - <<PYEOF
hooks = '$HOOKS_FILE'
cls   = '$PROXY_CLASS'
app   = '$APP_NAME'
base  = '$BASE_PATH'

OK   = '\033[0;32m\xe2\x9c\x93\033[0m'
SKIP = '\033[1;33m\xe2\x80\x93\033[0m'
WARN = '\033[1;33m!\033[0m'

with open(hooks) as f:
    content = f.read()

additions = []

# page_renderer
if 'page_renderer' not in content:
    additions.append(
        '\n# Proxy Next.js through Frappe — routes ' + base + ' and /_next to Next.js\n'
        + 'page_renderer = ["' + cls + '"]\n'
    )
    print('   ' + OK + '  page_renderer added')
elif cls in content:
    print('   ' + SKIP + '  page_renderer already set  (skipped)')
else:
    print('   ' + WARN + '  page_renderer already set differently — add manually:')
    print('         page_renderer = ["' + cls + '"]')

# lifecycle hooks
lifecycle = [
    ('after_install', app + '.setup.after_install'),
    ('after_migrate', app + '.setup.after_migrate'),
    ('after_build',   app + '.build.after_build'),
]
lc_lines = []
for name, target in lifecycle:
    if target in content:
        print('   ' + SKIP + '  ' + name + ' already set  (skipped)')
    elif ('\n' + name + ' ') in content or ('\n' + name + '=') in content:
        print('   ' + WARN + '  ' + name + ' already set differently — check hooks.py manually')
    else:
        lc_lines.append(name + ' = "' + target + '"\n')
        print('   ' + OK + '  ' + name + ' added')

if lc_lines:
    additions.append('\n# Next.js lifecycle — auto-configure on install / migrate / build\n')
    additions.extend(lc_lines)

if additions:
    with open(hooks, 'a') as f:
        f.writelines(additions)
PYEOF

# ── 7. api.py ─────────────────────────────────────────────────────────────────
hdr "7 · setup.py — install / migrate lifecycle hooks"
SETUP_FILE="$PKG_DIR/setup.py"
if [[ -f "$SETUP_FILE" ]]; then
  skip "setup.py already exists"
else
  cat > "$SETUP_FILE" << 'PYEOF'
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

_APP_NAME = "__APP_NAME__"
_NEXTJS_DEFAULT_PORT = __NEXTJS_PORT__
_FRONTEND_CANDIDATES = ("__FRONTEND_DIR__",)


def _log(msg: str, level: str = "info") -> None:
    print(f"[{_APP_NAME}] {msg}")
    try:
        log = frappe.logger(_APP_NAME, allow_site=True)
        getattr(log, level)(f"[{_APP_NAME}] {msg}")
    except Exception:
        pass


def _app_root() -> str:
    return os.path.abspath(os.path.join(frappe.get_app_path(_APP_NAME), ".."))


def _bench_root() -> str:
    return os.path.abspath(os.path.join(frappe.get_app_path(_APP_NAME), "..", "..", ".."))


def _frontend_path() -> str | None:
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


def _patch_site_config() -> None:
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


def _npm_install() -> None:
    try:
        npm = shutil.which("npm")
        if not npm:
            _log("npm not found in PATH — skipping npm install", "warning")
            return

        frontend = _frontend_path()
        if not frontend:
            _log("No frontend directory found — skipping npm install", "warning")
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
            _log(f"npm install failed (exit {result.returncode}):\n{result.stderr.strip()}", "error")

    except subprocess.TimeoutExpired:
        _log("npm install timed out after 5 minutes", "error")
    except Exception:
        _log(f"_npm_install failed:\n{traceback.format_exc()}", "error")


def _patch_procfile() -> None:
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

        entry = f"\nnextjs: cd {rel_frontend} && npm run dev -- --port {_NEXTJS_DEFAULT_PORT}\n"
        with open(procfile_path, "a") as f:
            f.write(entry)
        _log(f"Procfile: added nextjs entry (cd {rel_frontend})")

    except Exception:
        _log(f"_patch_procfile failed:\n{traceback.format_exc()}", "error")


def _patch_supervisor() -> None:
    try:
        bench = _bench_root()
        config_dir = os.path.join(bench, "config", "supervisor.d")
        try:
            os.makedirs(config_dir, exist_ok=True)
        except OSError:
            pass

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


def after_install() -> None:
    _log("Running after_install ...")
    _patch_site_config()
    _npm_install()
    _patch_procfile()
    _patch_supervisor()
    frappe.clear_cache()
    _log("after_install complete")


def after_migrate() -> None:
    _log("Running after_migrate ...")
    _patch_site_config()
    _log("after_migrate complete")
PYEOF
  sedi "s|__APP_NAME__|$APP_NAME|g"         "$SETUP_FILE"
  sedi "s|__NEXTJS_PORT__|$NEXTJS_PORT|g"   "$SETUP_FILE"
  sedi "s|__FRONTEND_DIR__|$FRONTEND_DIR|g" "$SETUP_FILE"
  ok "setup.py created"
fi

# ── 8. build.py ───────────────────────────────────────────────────────────────
hdr "8 · build.py — production build hook"
BUILD_FILE="$PKG_DIR/build.py"
if [[ -f "$BUILD_FILE" ]]; then
  skip "build.py already exists"
else
  cat > "$BUILD_FILE" << 'PYEOF'
"""
Frappe lifecycle hook: after_build.

Runs `npm run build` when `bench build` is invoked in a production context.
Gated behind NEXTJS_BUILD=1 — set it during production deploys.

Usage:
    NEXTJS_BUILD=1 bench build          # production deploy
    SKIP_NEXTJS_BUILD=1 bench build     # CI asset-only build
"""

import os
import shutil
import subprocess
import traceback

from __APP_NAME__.setup import _frontend_path, _log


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
        raise RuntimeError("npm not found in PATH — cannot run Next.js build")

    frontend = _frontend_path()
    if not frontend:
        raise RuntimeError("No frontend directory found — cannot build")

    node_modules = os.path.join(frontend, "node_modules")
    if not os.path.isdir(node_modules):
        _log("node_modules missing — running npm install first ...")
        install = subprocess.run([npm, "install"], cwd=frontend, timeout=300)
        if install.returncode != 0:
            raise RuntimeError(f"npm install failed with exit {install.returncode}")

    _log(f"Running npm run build in {frontend} ...")
    try:
        result = subprocess.run(
            [npm, "run", "build"],
            cwd=frontend,
            timeout=600,
            check=False,
        )
    except subprocess.TimeoutExpired:
        raise RuntimeError("npm run build timed out after 10 minutes") from None
    except Exception:
        raise RuntimeError(
            f"Unexpected error during Next.js build:\n{traceback.format_exc()}"
        ) from None

    if result.returncode != 0:
        raise RuntimeError(
            f"npm run build failed with exit {result.returncode}. "
            "Check the output above."
        )

    _log("npm run build complete")
PYEOF
  sedi "s|__APP_NAME__|$APP_NAME|g" "$BUILD_FILE"
  ok "build.py created"
fi

# ── 9. api.py ─────────────────────────────────────────────────────────────────
hdr "9 · api.py — whitelisted Frappe methods"
API_FILE="$PKG_DIR/api.py"
if [[ -f "$API_FILE" ]]; then
  skip "api.py already exists — not overwriting"
else
  cat > "$API_FILE" << 'PYEOF'
import frappe
import frappe.sessions


@frappe.whitelist(allow_guest=True)
def get_csrf_token():
    """Return the CSRF token for the current session.
    Called server-side from Next.js before mutating API requests."""
    return frappe.sessions.get_csrf_token()


@frappe.whitelist()
def create_user(first_name: str, email: str, last_name: str = "", password: str = ""):
    """Create a new Frappe user. Requires an authenticated session."""
    first_name = first_name.strip()
    email = email.strip()

    if not first_name:
        frappe.throw("First name is required", frappe.MandatoryError)
    if not email:
        frappe.throw("Email is required", frappe.MandatoryError)
    if frappe.db.exists("User", email):
        frappe.throw(f"User with email {email} already exists", frappe.DuplicateEntryError)

    user = frappe.new_doc("User")
    user.first_name = first_name
    user.last_name = last_name.strip()
    user.email = email

    if password.strip():
        user.new_password = password.strip()
        user.send_welcome_email = 0
    else:
        user.send_welcome_email = 1

    user.insert()
    frappe.db.commit()

    return {
        "name": user.name,
        "full_name": user.full_name,
        "email": user.email,
        "enabled": user.enabled,
    }
PYEOF
  ok "api.py created (get_csrf_token + create_user)"
fi

# ── 8. Sample pages ───────────────────────────────────────────────────────────
hdr "10 · Sample pages"
if [[ "$SKIP_SAMPLE" == true ]]; then
  skip "sample pages (--skip-sample passed)"
else
  APP_DIR="$FRONTEND_APP_DIR/app"
  mkdir -p "$APP_DIR/users/new" "$APP_DIR/users/__USERNAME_PARAM__"

  # ---- app/page.tsx (home) --------------------------------------------------
  cat > "$APP_DIR/page.tsx" << 'EOF'
import type { Metadata } from "next";

export const metadata: Metadata = {
  title: "Next.js + Frappe",
  description:
    "Next.js SSR running inside a Frappe bench — shared session, " +
    "Server Actions with CSRF handled server-side.",
};

const FEATURES = [
  { icon: "⚡", title: "Server-Side Rendering" },
  { icon: "🔀", title: "Built-in Proxy" },
  { icon: "🔒", title: "Shared Session" },
  { icon: "🛡️", title: "CSRF — Server-Side Only" },
  { icon: "🔍", title: "SEO-Ready" },
  { icon: "🧩", title: "Whitelisted Python API" },
];

export default function HomePage() {
  return (
    <div className="min-h-screen bg-white dark:bg-zinc-950 text-black dark:text-white">

      {/* Hero */}
      <section className="max-w-2xl mx-auto px-6 pt-20 pb-14 text-center">
        <div className="inline-flex items-center gap-2 bg-zinc-100 dark:bg-zinc-900
                        border border-zinc-200 dark:border-zinc-800 rounded-full
                        px-3 py-1 text-xs text-zinc-500 mb-7">
          <span className="w-1.5 h-1.5 rounded-full bg-green-400 animate-pulse" />
          Running inside Frappe bench
        </div>

        <h1 className="text-4xl font-bold tracking-tight mb-4">
          Next.js&nbsp;
          <span className="text-zinc-300 dark:text-zinc-700">×</span>
          &nbsp;Frappe
        </h1>

        <p className="text-zinc-500 dark:text-zinc-400 leading-relaxed mb-8">
          Full SSR frontend inside a Frappe custom app — shared session,
          Server Actions with CSRF handled server-side, and SEO-ready HTML
          served through Frappe's own request pipeline.
        </p>

        <div className="flex items-center justify-center gap-3">
          <a href="https://github.com/devlpr-nitish/nextjs-frappe/"
             target="_blank" rel="noopener noreferrer"
             className="inline-flex items-center gap-2 px-5 py-2.5 rounded-full
                        bg-black dark:bg-white text-white dark:text-black
                        text-sm font-medium hover:opacity-80 transition">
            <svg className="w-4 h-4" viewBox="0 0 24 24" fill="currentColor">
              <path d="M12 2C6.477 2 2 6.477 2 12c0 4.418 2.865 8.166 6.839 9.489.5.092.682-.217.682-.482 0-.237-.009-.868-.013-1.703-2.782.604-3.369-1.341-3.369-1.341-.454-1.154-1.11-1.462-1.11-1.462-.908-.62.069-.608.069-.608 1.003.07 1.531 1.03 1.531 1.03.892 1.529 2.341 1.087 2.91.831.092-.646.35-1.086.636-1.336-2.22-.253-4.555-1.11-4.555-4.943 0-1.091.39-1.984 1.029-2.683-.103-.253-.446-1.27.098-2.647 0 0 .84-.269 2.75 1.025A9.578 9.578 0 0 1 12 6.836a9.59 9.59 0 0 1 2.504.337c1.909-1.294 2.747-1.025 2.747-1.025.546 1.377.202 2.394.1 2.647.64.699 1.028 1.592 1.028 2.683 0 3.842-2.339 4.687-4.566 4.935.359.309.678.919.678 1.852 0 1.336-.012 2.415-.012 2.743 0 .267.18.578.688.48C19.138 20.163 22 16.418 22 12c0-5.523-4.477-10-10-10z" />
            </svg>
            Star on GitHub
          </a>
        </div>
      </section>

      {/* Feature grid */}
      <section className="max-w-2xl mx-auto px-6 pb-20">
        <div className="grid sm:grid-cols-2 gap-3">
          {FEATURES.map(f => (
            <div key={f.title}
                 className="rounded-xl border border-zinc-100 dark:border-zinc-800
                            bg-zinc-50 dark:bg-zinc-900 px-5 py-3
                            flex items-center gap-2">
              <span>{f.icon}</span>
              <p className="text-sm font-semibold">{f.title}</p>
            </div>
          ))}
        </div>
      </section>

      {/* Footer */}
      <footer className="border-t border-zinc-100 dark:border-zinc-900">
        <div className="max-w-2xl mx-auto px-6 py-6 flex items-center
                        justify-between text-xs text-zinc-400">
          <span>Next.js + Frappe Integration</span>
          <a href="https://www.devlprnitish.tech/"
             target="_blank" rel="noopener noreferrer"
             className="text-blue-500 hover:text-blue-400 transition underline underline-offset-2">
            Built by Nitish Kumar
          </a>
        </div>
      </footer>
    </div>
  );
}
EOF

  # ---- app/users/page.tsx (list) --------------------------------------------
  cat > "$APP_DIR/users/page.tsx" << 'EOF'
import { cookies } from "next/headers";
import Link from "next/link";
import { FRAPPE_URL } from "@/lib/config";

interface User {
  name: string;
  full_name: string;
  email: string;
  user_image: string | null;
  enabled: number;
}

async function getUsers(): Promise<User[]> {
  const cookieStore = await cookies();
  const cookieHeader = cookieStore.getAll().map(c => `${c.name}=${c.value}`).join("; ");
  const url =
    `${FRAPPE_URL}/api/resource/User` +
    `?fields=["name","full_name","email","user_image","enabled"]` +
    `&filters=[["enabled","=",1]]&limit_page_length=50&order_by=full_name asc`;

  const res = await fetch(url, { headers: { Cookie: cookieHeader }, cache: "no-store" });
  if (!res.ok) return [];
  const data = await res.json();
  return data.data ?? [];
}

function Avatar({ user }: { user: User }) {
  const initials = (user.full_name || user.name)
    .split(" ").slice(0, 2).map((w: string) => w[0]).join("").toUpperCase();

  if (user.user_image) {
    return (
      <img src={`${FRAPPE_URL}${user.user_image}`} alt={user.full_name}
           className="w-10 h-10 rounded-full object-cover" />
    );
  }
  return (
    <div className="w-10 h-10 rounded-full bg-zinc-200 dark:bg-zinc-700
                    flex items-center justify-center text-sm font-semibold
                    text-zinc-600 dark:text-zinc-300">
      {initials}
    </div>
  );
}

export default async function UsersPage() {
  const users = await getUsers();
  return (
    <div className="min-h-screen bg-zinc-50 dark:bg-black px-6 py-12">
      <div className="max-w-2xl mx-auto">
        <div className="flex items-center justify-between mb-8">
          <h1 className="text-2xl font-semibold text-black dark:text-white">Users</h1>
          <Link href="/users/new"
                className="inline-flex items-center gap-2 px-4 py-2 rounded-full
                           bg-black dark:bg-white text-white dark:text-black
                           text-sm font-medium hover:opacity-80 transition">
            + New User
          </Link>
        </div>
        {users.length === 0 ? (
          <p className="text-zinc-500">No users found. Make sure you are logged in to Frappe.</p>
        ) : (
          <ul className="divide-y divide-zinc-100 dark:divide-zinc-800
                         border border-zinc-100 dark:border-zinc-800
                         rounded-xl bg-white dark:bg-zinc-900">
            {users.map(user => (
              <li key={user.name}>
                <Link href={`/users/${encodeURIComponent(user.name)}`}
                      className="flex items-center gap-4 px-5 py-4
                                 hover:bg-zinc-50 dark:hover:bg-zinc-800 transition">
                  <Avatar user={user} />
                  <div className="flex-1 min-w-0">
                    <p className="font-medium text-black dark:text-white truncate">
                      {user.full_name || user.name}
                    </p>
                    <p className="text-sm text-zinc-500 truncate">{user.email}</p>
                  </div>
                  <span className="text-zinc-400">›</span>
                </Link>
              </li>
            ))}
          </ul>
        )}
      </div>
    </div>
  );
}
EOF

  # ---- app/users/[username]/page.tsx (profile) ------------------------------
  mkdir -p "$APP_DIR/users/[username]"
  cat > "$APP_DIR/users/[username]/page.tsx" << 'EOF'
import { cookies } from "next/headers";
import Link from "next/link";
import { notFound } from "next/navigation";
import { FRAPPE_URL } from "@/lib/config";

interface UserDetail {
  name: string; full_name: string; email: string;
  user_image: string | null; enabled: number;
  first_name: string; last_name: string;
  phone: string; mobile_no: string; location: string; creation: string;
}

async function getUser(username: string): Promise<UserDetail | null> {
  const cookieStore = await cookies();
  const cookieHeader = cookieStore.getAll().map(c => `${c.name}=${c.value}`).join("; ");
  const res = await fetch(
    `${FRAPPE_URL}/api/resource/User/${encodeURIComponent(username)}`,
    { headers: { Cookie: cookieHeader }, cache: "no-store" }
  );
  if (!res.ok) return null;
  return (await res.json()).data ?? null;
}

export default async function UserProfilePage({
  params,
}: {
  params: Promise<{ username: string }>;
}) {
  const { username } = await params;
  const user = await getUser(decodeURIComponent(username));
  if (!user) notFound();

  const joined = user.creation
    ? new Date(user.creation).toLocaleDateString("en-US", {
        year: "numeric", month: "long", day: "numeric",
      })
    : null;

  return (
    <div className="min-h-screen bg-zinc-50 dark:bg-black px-6 py-12">
      <div className="max-w-xl mx-auto">
        <Link href="/users"
              className="inline-flex items-center gap-1 text-sm text-zinc-500
                         hover:text-black dark:hover:text-white mb-8 transition">
          ‹ All Users
        </Link>

        <div className="bg-white dark:bg-zinc-900 border border-zinc-100
                        dark:border-zinc-800 rounded-xl overflow-hidden">
          <div className="bg-zinc-100 dark:bg-zinc-800 h-20 relative">
            <div className="absolute -bottom-10 left-6">
              {user.user_image ? (
                <img src={`${FRAPPE_URL}${user.user_image}`} alt={user.full_name}
                     className="w-20 h-20 rounded-full object-cover ring-4
                                ring-white dark:ring-zinc-900" />
              ) : (
                <div className="w-20 h-20 rounded-full bg-zinc-200 dark:bg-zinc-700
                                ring-4 ring-white dark:ring-zinc-900
                                flex items-center justify-center text-2xl font-bold
                                text-zinc-600 dark:text-zinc-300">
                  {(user.full_name || user.name).split(" ").slice(0, 2)
                    .map(w => w[0]).join("").toUpperCase()}
                </div>
              )}
            </div>
          </div>

          <div className="pt-14 px-6 pb-6">
            <div className="flex items-start justify-between">
              <div>
                <h1 className="text-xl font-semibold text-black dark:text-white">
                  {user.full_name || user.name}
                </h1>
                <p className="text-sm text-zinc-500 mt-0.5">{user.email}</p>
              </div>
              <span className={`text-xs font-medium px-2.5 py-1 rounded-full ${
                user.enabled
                  ? "bg-green-50 text-green-700 dark:bg-green-900/30 dark:text-green-400"
                  : "bg-zinc-100 text-zinc-500 dark:bg-zinc-800 dark:text-zinc-400"
              }`}>
                {user.enabled ? "Active" : "Disabled"}
              </span>
            </div>

            <dl className="mt-6 grid grid-cols-2 gap-x-6 gap-y-4 text-sm">
              {([
                ["First Name", user.first_name],
                ["Last Name",  user.last_name],
                ["Phone",      user.phone],
                ["Mobile",     user.mobile_no],
                ["Location",   user.location],
                ["Member Since", joined],
              ] as [string, string | null][]).map(([label, value]) =>
                value ? (
                  <div key={label}>
                    <dt className="text-xs font-medium text-zinc-400 uppercase tracking-wide">
                      {label}
                    </dt>
                    <dd className="mt-1 text-black dark:text-white">{value}</dd>
                  </div>
                ) : null
              )}
            </dl>
          </div>
        </div>
      </div>
    </div>
  );
}
EOF

  # ---- app/users/actions.ts (Server Action) ----------------------------------
  cat > "$APP_DIR/users/actions.ts" << 'TSEOF'
"use server";

import { cookies } from "next/headers";
import { redirect } from "next/navigation";
import { FRAPPE_URL } from "@/lib/config";

const FRAPPE_API = FRAPPE_URL;

async function fetchCsrfToken(cookieHeader: string): Promise<string> {
  const res = await fetch(
    `${FRAPPE_API}/api/method/__APP_NAME__.api.get_csrf_token`,
    { headers: { Cookie: cookieHeader } }
  );
  if (!res.ok) return "";
  const data = await res.json();
  return data.message ?? "";
}

export interface ActionState { error?: string }

export async function createUserAction(
  _prev: ActionState,
  formData: FormData
): Promise<ActionState> {
  const first_name = (formData.get("first_name") as string)?.trim() ?? "";
  const last_name  = (formData.get("last_name")  as string)?.trim() ?? "";
  const email      = (formData.get("email")      as string)?.trim() ?? "";
  const password   = (formData.get("password")   as string)?.trim() ?? "";

  if (!first_name) return { error: "First name is required" };
  if (!email)      return { error: "Email is required" };
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email))
    return { error: "Invalid email address" };

  const cookieStore = await cookies();
  const cookieHeader = cookieStore.getAll()
    .map(c => `${c.name}=${c.value}`).join("; ");

  const csrfToken = await fetchCsrfToken(cookieHeader);

  const res = await fetch(
    `${FRAPPE_API}/api/method/__APP_NAME__.api.create_user`,
    {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        Cookie: cookieHeader,
        "X-Frappe-CSRF-Token": csrfToken,
      },
      body: JSON.stringify({ first_name, last_name, email, password }),
    }
  );

  const data = await res.json();
  if (!res.ok) {
    const message =
      data?.exception?.split("\n").at(-1)?.trim() ??
      data?.message ??
      "Failed to create user";
    return { error: message };
  }

  redirect(`/users/${encodeURIComponent(data.message.name)}`);
}
TSEOF
  sedi "s|__APP_NAME__|$APP_NAME|g" "$APP_DIR/users/actions.ts"

  # ---- app/users/new/page.tsx (create form) ----------------------------------
  cat > "$APP_DIR/users/new/page.tsx" << 'EOF'
"use client";

import Link from "next/link";
import { useActionState } from "react";
import { createUserAction } from "../actions";

export default function NewUserPage() {
  const [state, formAction, pending] = useActionState(createUserAction, {});

  return (
    <div className="min-h-screen bg-zinc-50 dark:bg-black px-6 py-12">
      <div className="max-w-lg mx-auto">
        <Link href="/users"
              className="inline-flex items-center gap-1 text-sm text-zinc-500
                         hover:text-black dark:hover:text-white mb-8 transition">
          ‹ All Users
        </Link>

        <div className="bg-white dark:bg-zinc-900 border border-zinc-100
                        dark:border-zinc-800 rounded-xl p-6">
          <h1 className="text-xl font-semibold text-black dark:text-white mb-6">
            New User
          </h1>

          <form action={formAction} method="post" className="space-y-4">
            <div className="grid grid-cols-2 gap-4">
              {(["first_name", "last_name"] as const).map(field => (
                <div key={field}>
                  <label htmlFor={field}
                         className="block text-sm font-medium text-zinc-700
                                    dark:text-zinc-300 mb-1.5 capitalize">
                    {field.replace("_", " ")}
                    {field === "first_name" && <span className="text-red-500"> *</span>}
                  </label>
                  <input id={field} name={field} type="text"
                         required={field === "first_name"}
                         placeholder={field === "first_name" ? "John" : "Doe"}
                         className="w-full rounded-lg border border-zinc-200 dark:border-zinc-700
                                    bg-white dark:bg-zinc-800 px-3.5 py-2.5 text-sm
                                    text-black dark:text-white placeholder-zinc-400
                                    focus:outline-none focus:ring-2 focus:ring-black
                                    dark:focus:ring-white focus:border-transparent transition" />
                </div>
              ))}
            </div>

            <div>
              <label htmlFor="email"
                     className="block text-sm font-medium text-zinc-700 dark:text-zinc-300 mb-1.5">
                Email <span className="text-red-500">*</span>
              </label>
              <input id="email" name="email" type="email" required
                     placeholder="john@example.com"
                     className="w-full rounded-lg border border-zinc-200 dark:border-zinc-700
                                bg-white dark:bg-zinc-800 px-3.5 py-2.5 text-sm
                                text-black dark:text-white placeholder-zinc-400
                                focus:outline-none focus:ring-2 focus:ring-black
                                dark:focus:ring-white focus:border-transparent transition" />
            </div>

            <div>
              <label htmlFor="password"
                     className="block text-sm font-medium text-zinc-700 dark:text-zinc-300 mb-1.5">
                Password
              </label>
              <input id="password" name="password" type="password"
                     placeholder="Leave blank to send welcome email"
                     className="w-full rounded-lg border border-zinc-200 dark:border-zinc-700
                                bg-white dark:bg-zinc-800 px-3.5 py-2.5 text-sm
                                text-black dark:text-white placeholder-zinc-400
                                focus:outline-none focus:ring-2 focus:ring-black
                                dark:focus:ring-white focus:border-transparent transition" />
            </div>

            {state?.error && (
              <div className="rounded-lg bg-red-50 dark:bg-red-900/20 border
                              border-red-200 dark:border-red-800 px-4 py-3
                              text-sm text-red-700 dark:text-red-400">
                {state.error}
              </div>
            )}

            <div className="flex items-center justify-end gap-3 pt-2">
              <Link href="/users"
                    className="px-4 py-2.5 text-sm font-medium text-zinc-600
                               dark:text-zinc-400 hover:text-black dark:hover:text-white
                               transition">
                Cancel
              </Link>
              <button type="submit" disabled={pending}
                      className="inline-flex items-center gap-2 px-5 py-2.5
                                 rounded-full bg-black dark:bg-white text-white
                                 dark:text-black text-sm font-medium
                                 hover:opacity-80 disabled:opacity-50
                                 disabled:cursor-not-allowed transition">
                {pending ? "Creating…" : "Create User"}
              </button>
            </div>
          </form>
        </div>
      </div>
    </div>
  );
}
EOF

  # Rename the dynamic segment placeholder
  if [[ -d "$APP_DIR/users/__USERNAME_PARAM__" ]]; then
    mv "$APP_DIR/users/__USERNAME_PARAM__" "$APP_DIR/users/[username]"
  fi

  ok "app/page.tsx               — home"
  ok "app/users/page.tsx         — user list (server component)"
  ok "app/users/[username]/page.tsx — user profile (server component)"
  ok "app/users/new/page.tsx     — create form (client component + useActionState)"
  ok "app/users/actions.ts       — server action (CSRF + Frappe API)"
fi

# ── 9. Procfile ───────────────────────────────────────────────────────────────
hdr "11 · Procfile — add nextjs process"
PROCFILE_ENTRY="nextjs: cd apps/$APP_NAME/$FRONTEND_DIR && npm run dev -- --port $NEXTJS_PORT"
if grep -qE "^nextjs:" Procfile; then
  skip "nextjs process already in Procfile"
else
  printf "\n%s\n" "$PROCFILE_ENTRY" >> Procfile
  ok "Added: $PROCFILE_ENTRY"
fi

# ── 10. site_config.json ──────────────────────────────────────────────────────
hdr "12 · site_config.json — allowed_referrers + nextjs_url"
python3 - <<PYEOF
import json, sys

path        = 'sites/$SITE_NAME/site_config.json'
frappe_url  = '$FRAPPE_URL'
nextjs_url  = '$NEXTJS_URL'

with open(path) as f:
    cfg = json.load(f)

referrers = cfg.get('allowed_referrers', [])
added_ref = frappe_url not in referrers
if added_ref:
    referrers.append(frappe_url)
cfg['allowed_referrers'] = referrers

cfg['nextjs_url'] = nextjs_url

with open(path, 'w') as f:
    json.dump(cfg, f, indent=1)
    f.write('\n')

if added_ref:
    print(f'   \033[0;32m✓\033[0m  allowed_referrers += {frappe_url}')
else:
    print(f'   \033[1;33m–\033[0m  {frappe_url} already in allowed_referrers (skipped)')
print(f'   \033[0;32m✓\033[0m  nextjs_url = {nextjs_url}')
PYEOF

# ── 11. Clear Frappe cache ────────────────────────────────────────────────────
hdr "13 · Clear Frappe cache"
bench --site "$SITE_NAME" clear-cache 2>&1 | sed 's/^/   /'
ok "Cache cleared"

# ─── Done ─────────────────────────────────────────────────────────────────────
printf "\n${BOLD}${GREEN}Setup complete!${NC}\n"
printf '%s\n' "$(printf '─%.0s' $(seq 1 52))"
printf "\n"
info "Start the bench:      ${BOLD}bench start${NC}"
info "Open in browser:      ${BOLD}${FRAPPE_URL}${BASE_PATH}${NC}"
[[ "$SKIP_SAMPLE" == false ]] && \
info "Sample pages at:      ${BOLD}${FRAPPE_URL}${BASE_PATH}/users${NC}"
printf "\n"
info "To change Next.js URL later, add to sites/$SITE_NAME/site_config.json:"
info "  ${DIM}\"nextjs_url\": \"http://your-host:$NEXTJS_PORT\"${NC}"
printf "\n"
printf '%s\n' "$(printf '─%.0s' $(seq 1 52))"
printf "\n  ${BOLD}Thanks for using this setup!${NC}\n"
printf "  Built by ${CYAN}Nitish${NC} · ${DIM}https://x.com/devlprnitish${NC}\n"
printf "  If anything breaks or you need help, reach out on X.\n\n"