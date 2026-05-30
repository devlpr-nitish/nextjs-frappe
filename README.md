# Next.js + Frappe Integration

A shell script that scaffolds a full **Next.js (App Router, TypeScript)** frontend inside any existing **Frappe** custom app — wiring up static export, asset routing, Frappe boot context injection, and `bench build` integration in one command.

---

## What It Does

Running `setup-nextjs-frappe.sh` from your Frappe app root (`apps/{app_name}/`) will:

1. **Create a Next.js app** (via `create-next-app`) in a `frontend/` subdirectory (name is configurable).
2. **Write `next.config.ts`** — sets `output: "export"`, `basePath`, and `assetPrefix` so the static build is served correctly by Frappe under `/assets/{app_name}/{frontend_dir}/`.
3. **Update `package.json` scripts** — adds `build`, `copy-html-entry`, and `cleanup-symlink` scripts that copy the Next.js `out/` directory into the Frappe app's `public/` and run the post-build processor.
4. **Create `scripts/postbuild.mjs`** — walks every built HTML file, injects `frappe.session.csrf_token` and `frappe_boot` into `</body>`, then writes Frappe `www/` page files so each route is served as a proper Frappe page.
5. **Create `lib/public-url.ts`** — a tiny helper that prefixes asset paths with the correct `NEXT_PUBLIC_ASSET_PREFIX` so images and files resolve in both dev and production.
6. **Write a branded `app/page.tsx`** landing page and add CSS animations to `globals.css`.
7. **Create Frappe Python files:**
   - `{app}/build.py` — `after_build()` hook that triggers `npm run build` during `bench build`.
   - `{app}/page_context.py` — provides `get_context()` and `get_boot()` (CSRF token, site name, Frappe version, timezone).
   - `{app}/www/{frontend_dir}.py` — Frappe www page entry + a `get_context_for_dev` whitelisted method.
8. **Patch `hooks.py`** — appends `after_build = "{app}.build.after_build"` if not already present.

---

## Requirements

- Node.js ≥ 18 and npm
- A Frappe development environment (`bench`)
- Script must be run from the Frappe app root: `apps/{app_name}/`

---

## Setup

### 1. Make the script executable

```bash
chmod +x setup-nextjs-frappe.sh
```

> The script at `setup-nextjs-frappe.sh` may already be executable (`-rwxr-xr-x`). You can check with `ls -l setup-nextjs-frappe.sh`.

### 2. Run from your Frappe app root

```bash
# Navigate to your app inside the bench apps folder
cd /path/to/bench/apps/{your_app_name}

# Copy or move the script here, then run:
./setup-nextjs-frappe.sh
```

The script auto-detects your Frappe app name from the current directory. It will prompt you to confirm:

```
  Frappe app name [your_app]:       ← press Enter to accept
  Frontend directory name [frontend]: ← press Enter or type a custom name
  Proceed? [Y/n]: Y
```

### 3. Install frontend dependencies

```bash
cd frontend && npm install
```

### 4. Build and deploy via bench

```bash
bench build --app your_app
```

This runs the Frappe `after_build` hook, which triggers `npm run build` inside `frontend/`, copies the static output into `{app}/public/frontend/`, and generates the Frappe `www/` route files.

---

## Development

Start the Next.js dev server locally (no Frappe needed):

```bash
cd frontend && npm run dev
# → http://localhost:3000
```

In dev mode, `basePath` and `assetPrefix` are empty, so the app works as a standard Next.js app.

---

## Project Structure After Setup

```
apps/{app_name}/
├── {app_name}/
│   ├── hooks.py            ← after_build hook added
│   ├── build.py            ← triggers npm run build
│   ├── page_context.py     ← Frappe boot context provider
│   └── www/
│       ├── frontend.py     ← root www page
│       └── frontend/       ← per-route www pages (generated on build)
└── frontend/               ← Next.js app
    ├── app/
    │   ├── page.tsx
    │   └── globals.css
    ├── lib/
    │   └── public-url.ts   ← asset path helper
    ├── scripts/
    │   └── postbuild.mjs   ← boot injection + www file generator
    └── next.config.ts      ← static export config
```

---

## Using Assets

Use the `publicUrl` helper for any images or static files so paths resolve correctly in both dev and production:

```tsx
import { publicUrl } from "@/lib/public-url";

<img src={publicUrl("/logo.png")} alt="Logo" />
```

---

## How Frappe Boot Context Works

On each page load, Frappe renders the HTML through its template engine. The post-build script wraps every HTML file so Frappe injects:

```html
<script>
  window.csrf_token = '{{ frappe.session.csrf_token }}';
  window.frappe_boot = {{ boot | tojson }};
</script>
```

Access these in your Next.js code via `window.frappe_boot` and `window.csrf_token`.

---

## Support

If you run into any issues or have questions, reach out on X:
[@devlprnitish](https://x.com/devlprnitish)

---

Built with ♥ by [Nitish Kumar](https://www.devlprnitish.tech/)