#!/usr/bin/env bash
# ============================================================
# Next.js + Frappe Integration Setup
# Run from your Frappe app root: apps/{app_name}/
# ============================================================
set -euo pipefail

GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; RED='\033[0;31m'; NC='\033[0m'
log()    { echo -e "${GREEN}✔${NC}  $*"; }
warn()   { echo -e "${YELLOW}⚠${NC}  $*"; }
error()  { echo -e "${RED}✖${NC}  $*"; echo -e "\n  ${YELLOW}Need help? Reach out on X → https://x.com/devlprnitish${NC}"; exit 1; }
header() { echo -e "\n${CYAN}── $* ──${NC}"; }

# ─── Inputs ──────────────────────────────────────────────────────────────────
echo -e "${CYAN}"
echo "  ┌────────────────────────────────────────────┐"
echo "  │   Next.js + Frappe Integration Setup       │"
echo "  └────────────────────────────────────────────┘"
echo -e "${NC}"

# Auto-detect app name from current directory
DETECTED_APP=""
for d in */; do
  if [[ -f "${d}hooks.py" && -f "${d}__init__.py" ]]; then
    DETECTED_APP="${d%/}"; break
  fi
done

if [[ -n "$DETECTED_APP" ]]; then
  read -rp "  Frappe app name [${DETECTED_APP}]: " APP_NAME
  APP_NAME="${APP_NAME:-$DETECTED_APP}"
else
  read -rp "  Frappe app name (e.g. my_app): " APP_NAME
  [[ -z "$APP_NAME" ]] && error "App name is required."
fi

read -rp "  Frontend directory name [frontend]: " FRONTEND_DIR
FRONTEND_DIR="${FRONTEND_DIR:-frontend}"

ASSET_PREFIX="/assets/${APP_NAME}/${FRONTEND_DIR}"
BASE_PATH="/${FRONTEND_DIR}"

echo ""
echo "  App name     : ${APP_NAME}"
echo "  Frontend dir : ${FRONTEND_DIR}"
echo "  Asset prefix : ${ASSET_PREFIX}"
echo "  Base path    : ${BASE_PATH}"
echo ""
read -rp "  Proceed? [Y/n]: " CONFIRM
[[ "$CONFIRM" == "n" || "$CONFIRM" == "N" ]] && echo "Aborted." && exit 0

# ─── Prerequisites ────────────────────────────────────────────────────────────
header "Checking prerequisites"
command -v node >/dev/null 2>&1 || error "Node.js not found. Install from https://nodejs.org"
command -v npm  >/dev/null 2>&1 || error "npm not found."
command -v npx  >/dev/null 2>&1 || error "npx not found."
log "Node $(node -v), npm $(npm -v)"

# ─── Validate we are in the right directory ───────────────────────────────────
[[ -d "$APP_NAME" ]]           || error "Directory '${APP_NAME}/' not found. Run this script from your Frappe app root (apps/${APP_NAME}/)."
[[ -f "${APP_NAME}/hooks.py" ]] || error "'${APP_NAME}/hooks.py' not found. Are you sure this is a Frappe app directory?"

# ─── Create Next.js app ───────────────────────────────────────────────────────
header "Creating Next.js app → ./${FRONTEND_DIR}"

if [[ -d "$FRONTEND_DIR" ]]; then
  warn "Directory '${FRONTEND_DIR}/' already exists — skipping create-next-app."
else
  npx create-next-app@latest "$FRONTEND_DIR" \
    --typescript --eslint --app --no-src-dir --import-alias "@/*"
fi

# ─── next.config.ts ──────────────────────────────────────────────────────────
header "Writing next.config.ts"

cat > "${FRONTEND_DIR}/next.config.ts" << TSEOF
import type { NextConfig } from "next";
import { PHASE_DEVELOPMENT_SERVER } from "next/constants";

const ASSET_PREFIX = "/assets/${APP_NAME}/${FRONTEND_DIR}";
const BASE_PATH = "/${FRONTEND_DIR}";

export default function config(phase: string): NextConfig {
  const isDev = phase === PHASE_DEVELOPMENT_SERVER;
  return {
    output: "export",
    basePath: isDev ? "" : BASE_PATH,
    assetPrefix: isDev ? "" : ASSET_PREFIX,
    env: {
      NEXT_PUBLIC_ASSET_PREFIX: isDev ? "" : ASSET_PREFIX,
    },
    images: {
      unoptimized: true,
    },
  };
}
TSEOF
log "next.config.ts"

# ─── package.json scripts ─────────────────────────────────────────────────────
header "Updating package.json"

node -e "
const fs = require('fs');
const p = '${FRONTEND_DIR}/package.json';
const pkg = JSON.parse(fs.readFileSync(p, 'utf8'));
pkg.scripts = {
  ...pkg.scripts,
  build: 'next build && npm run copy-html-entry && npm run cleanup-symlink',
  'copy-html-entry': 'rm -rf ../${APP_NAME}/public/${FRONTEND_DIR} && cp -r out ../${APP_NAME}/public/${FRONTEND_DIR} && node scripts/postbuild.mjs',
  'cleanup-symlink': 'rm -f ../${APP_NAME}/public/node_modules',
};
fs.writeFileSync(p, JSON.stringify(pkg, null, 2) + '\n');
"
log "package.json"

# ─── scripts/postbuild.mjs ────────────────────────────────────────────────────
header "Creating build scripts"
mkdir -p "${FRONTEND_DIR}/scripts"

# NOTE: uses EOF (not 'EOF') so APP_NAME/FRONTEND_DIR are substituted,
# but \` and \$ are escaped where they belong to the JS source.
cat > "${FRONTEND_DIR}/scripts/postbuild.mjs" << MJSEOF
import { readFileSync, writeFileSync, mkdirSync, rmSync, readdirSync, statSync } from "fs";
import { fileURLToPath } from "url";
import { dirname, join, relative } from "path";

const __dirname = dirname(fileURLToPath(import.meta.url));
const publicFrontend = join(__dirname, "../../${APP_NAME}/public/${FRONTEND_DIR}");
const wwwDir        = join(__dirname, "../../${APP_NAME}/www");
const wwwFrontendDir = join(wwwDir, "${FRONTEND_DIR}");

const SKIP = new Set(["404.html", "_not-found.html"]);

const frappeBootScript = \`  <script>
    window.csrf_token = '{{ frappe.session.csrf_token }}';
    window.frappe_boot = {{ boot | tojson }};
  </script>\n\`;

const sharedPyContent = \`from ${APP_NAME}.page_context import get_context, no_cache  # noqa: F401\n\`;

function injectBoot(html) {
  return html.replace("</body>", \`\${frappeBootScript}</body>\`);
}

function* walkHtml(dir, base = dir) {
  for (const entry of readdirSync(dir)) {
    if (entry.startsWith("_") || entry === "node_modules") continue;
    const full = join(dir, entry);
    if (statSync(full).isDirectory()) {
      yield* walkHtml(full, base);
    } else if (entry.endsWith(".html") && !SKIP.has(entry)) {
      yield relative(base, full);
    }
  }
}

function resolveWwwPaths(relPath) {
  const segments = relPath.split("/");
  const fileName  = segments[segments.length - 1];
  const isIndex   = fileName === "index.html";
  const dirSegments = isIndex ? segments.slice(0, -1) : [...segments];

  if (isIndex) dirSegments.pop();
  else dirSegments[dirSegments.length - 1] = fileName.replace(".html", "");

  if (dirSegments.length === 0) {
    return { htmlPath: join(wwwDir, "${FRONTEND_DIR}.html"), pyPath: null };
  }

  const pageName = dirSegments.pop();
  const subDir   = join(wwwFrontendDir, ...dirSegments);
  mkdirSync(subDir, { recursive: true });
  return {
    htmlPath: join(subDir, \`\${pageName}.html\`),
    pyPath:   join(subDir, \`\${pageName}.py\`),
  };
}

// Wipe stale generated files on every build
rmSync(wwwFrontendDir, { recursive: true, force: true });
mkdirSync(wwwFrontendDir, { recursive: true });
writeFileSync(
  join(wwwFrontendDir, "__init__.py"),
  \`from ${APP_NAME}.page_context import get_context, no_cache  # noqa: F401\n\`
);

let count = 0;
for (const relPath of walkHtml(publicFrontend)) {
  const html = injectBoot(readFileSync(join(publicFrontend, relPath), "utf-8"));
  const { htmlPath, pyPath } = resolveWwwPaths(relPath);

  writeFileSync(htmlPath, html);
  if (pyPath) writeFileSync(pyPath, sharedPyContent);

  count++;
  console.log(\`✓ \${relPath} → \${htmlPath.replace(wwwDir + "/", "www/")}\`);
}
console.log(\`✓ Generated \${count} page(s)\`);
MJSEOF
log "scripts/postbuild.mjs"

# ─── lib/public-url.ts ────────────────────────────────────────────────────────
mkdir -p "${FRONTEND_DIR}/lib"

cat > "${FRONTEND_DIR}/lib/public-url.ts" << 'TSEOF'
const PREFIX = process.env.NEXT_PUBLIC_ASSET_PREFIX ?? "";
export const publicUrl = (path: string) => `${PREFIX}${path}`;
TSEOF
log "lib/public-url.ts"

# ─── app/page.tsx (branded landing page) ─────────────────────────────────────
header "Writing default page.tsx"

cat > "${FRONTEND_DIR}/app/page.tsx" << 'PAGEEOF'
export default function Home() {
  return (
    <div className="min-h-screen flex items-center justify-center bg-white dark:bg-black">
      <main className="flex flex-col items-center gap-10 text-center px-6">

        {/* Logos */}
        <div className="flex items-center gap-5 anim-fade-up delay-0">
          <img
            src="https://camo.githubusercontent.com/17c2a7e426a7bc98c14819fae7677b453df67d946d90637b0301adbb529ff09d/68747470733a2f2f696d672e736869656c64732e696f2f62616467652f4672617070652d626c61636b3f7374796c653d666c61742d737175617265266c6f676f3d667261707065"
            alt="Frappe"
            className="h-9 anim-float"
          />
          <span className="text-3xl font-light text-gray-300 dark:text-gray-600">×</span>
          <img
            src="https://camo.githubusercontent.com/42ff8abe335c3fbb822b1716f0efd4ecfc4245af7616c29fd15293073fb359c6/68747470733a2f2f696d672e736869656c64732e696f2f62616467652f4e6578742e6a732d626c61636b3f7374796c653d666c61742d737175617265266c6f676f3d6e6578742e6a73"
            alt="Next.js"
            className="h-9 float-delay"
          />
        </div>

        {/* Heading */}
        <div className="flex flex-col items-center gap-3 anim-fade-up delay-150">
          <h1 className="text-4xl font-bold tracking-tight text-black dark:text-white">
            Next.js + Frappe
          </h1>
          <p className="text-base text-gray-500 dark:text-gray-400 max-w-sm">
            A full Next.js frontend running inside a Frappe custom app — static export, per-route rendering, and Frappe boot context.
          </p>
        </div>

        {/* Status */}
        <div className="flex items-center gap-2 text-sm text-gray-400 dark:text-gray-600 anim-fade-up delay-300">
          <span className="inline-block w-2 h-2 rounded-full bg-green-400 animate-pulse"></span>
          Connected to Frappe
        </div>

        {/* Built by */}
        <div className="flex flex-col items-center gap-1 pt-4 border-t border-gray-100 dark:border-gray-800 w-full max-w-sm anim-fade-in delay-600">
          <p className="text-xs text-gray-400 dark:text-gray-600 uppercase tracking-widest">
            Built by
          </p>
          <a
            href="https://www.devlprnitish.tech/"
            target="_blank"
            rel="noopener noreferrer"
            className="text-base font-semibold text-black dark:text-white hover:underline underline-offset-4 transition-opacity duration-200 hover:opacity-70"
          >
            Nitish Kumar
          </a>
        </div>

      </main>
    </div>
  );
}
PAGEEOF
log "app/page.tsx"

# ─── app/globals.css (animations) ────────────────────────────────────────────
header "Adding animations to globals.css"

cat >> "${FRONTEND_DIR}/app/globals.css" << 'CSSEOF'

@keyframes fadeUp {
  from { opacity: 0; transform: translateY(24px); }
  to   { opacity: 1; transform: translateY(0); }
}

@keyframes fadeIn {
  from { opacity: 0; }
  to   { opacity: 1; }
}

@keyframes float {
  0%, 100% { transform: translateY(0px); }
  50%       { transform: translateY(-10px); }
}

.anim-fade-up {
  opacity: 0;
  animation: fadeUp 0.6s ease-out forwards;
}
.anim-fade-in {
  opacity: 0;
  animation: fadeIn 0.5s ease-out forwards;
}
.anim-float   { animation: float 3s ease-in-out infinite; }
.float-delay  { animation: float 3s ease-in-out 0.4s infinite; }
.delay-0   { animation-delay: 0ms; }
.delay-150 { animation-delay: 150ms; }
.delay-300 { animation-delay: 300ms; }
.delay-450 { animation-delay: 450ms; }
.delay-600 { animation-delay: 600ms; }
CSSEOF
log "app/globals.css"

# ─── Frappe: build.py ─────────────────────────────────────────────────────────
header "Creating Frappe integration files"

cat > "${APP_NAME}/build.py" << PYEOF
import os
import subprocess


def after_build():
	app_dir = os.path.dirname(os.path.abspath(__file__))
	frontend_dir = os.path.abspath(os.path.join(app_dir, "..", "${FRONTEND_DIR}"))
	if not os.path.exists(frontend_dir):
		print(f"[${APP_NAME}] No frontend directory found at {frontend_dir}, skipping.")
		return
	print("[${APP_NAME}] Building Next.js frontend...")
	subprocess.run(["npm", "run", "build"], cwd=frontend_dir, check=True)
	print("[${APP_NAME}] Next.js build complete.")
PYEOF
log "build.py"

# ─── Frappe: page_context.py ──────────────────────────────────────────────────

cat > "${APP_NAME}/page_context.py" << 'PYEOF'
import frappe
from frappe.utils import get_system_timezone

no_cache = 1


def get_context(context=None):
	csrf_token = frappe.sessions.get_csrf_token()
	ctx = context if context is not None else frappe._dict()
	ctx.boot = get_boot()
	ctx.boot.csrf_token = csrf_token
	return ctx


def get_boot():
	return frappe._dict(
		{
			"frappe_version": frappe.__version__,
			"site_name": frappe.local.site,
			"read_only_mode": frappe.flags.read_only,
			"system_timezone": get_system_timezone(),
		}
	)
PYEOF
log "page_context.py"

# ─── Frappe: www/{frontend_dir}.py ───────────────────────────────────────────
mkdir -p "${APP_NAME}/www"

cat > "${APP_NAME}/www/${FRONTEND_DIR}.py" << PYEOF
import frappe
from ${APP_NAME}.page_context import get_context, no_cache  # noqa: F401


@frappe.whitelist(methods=["POST"], allow_guest=True)
def get_context_for_dev():
	if not frappe.conf.developer_mode:
		frappe.throw("This method is only meant for developer mode")
	from ${APP_NAME}.page_context import get_boot
	return get_boot()
PYEOF
log "www/${FRONTEND_DIR}.py"

# ─── Frappe: hooks.py ─────────────────────────────────────────────────────────
header "Updating hooks.py"

HOOKS_FILE="${APP_NAME}/hooks.py"
if ! grep -q "^after_build" "$HOOKS_FILE"; then
  printf '\nafter_build = "%s.build.after_build"\n' "$APP_NAME" >> "$HOOKS_FILE"
  log "Added after_build hook"
else
  warn "after_build already active in hooks.py — skipped."
fi

# ─── Done ─────────────────────────────────────────────────────────────────────
echo ""
echo -e "${GREEN}┌─────────────────────────────────────────────┐${NC}"
echo -e "${GREEN}│  Setup complete!                            │${NC}"
echo -e "${GREEN}└─────────────────────────────────────────────┘${NC}"
echo ""
echo "  Next steps:"
echo -e "  1. ${CYAN}cd ${FRONTEND_DIR} && npm install${NC}"
echo -e "  2. ${CYAN}bench build --app ${APP_NAME}${NC}"
echo ""
echo "  Development server:"
echo -e "  ${CYAN}cd ${FRONTEND_DIR} && npm run dev${NC}  →  http://localhost:3000"
echo ""
echo "  When using images or public assets, use the helper:"
echo -e "  ${CYAN}import { publicUrl } from \"@/lib/public-url\"${NC}"
echo -e "  ${CYAN}<img src={publicUrl(\"/logo.png\")} />${NC}"
echo ""
echo -e "  ──────────────────────────────────────────────"
echo -e "  Built with ♥ by ${CYAN}Nitish${NC}"
echo -e "  Questions or issues? Hit me up on X:"
echo -e "  ${CYAN}https://x.com/devlprnitish${NC}"
echo -e "  ──────────────────────────────────────────────"
echo ""
