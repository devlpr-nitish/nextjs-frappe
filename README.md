# Why My First Next.js + Frappe Integration Failed — And How I Fixed It

*by Nitish Kumar · [devlprnitish.tech](https://www.devlprnitish.tech)*

---

A few months ago I published a shell script that scaffolded a Next.js frontend inside a Frappe custom app. The README looked clean. The setup worked locally. I wrote a blog post about it.

It failed in production. Not dramatically — it just quietly didn't do what I thought it did.

This post explains exactly what was wrong with that first approach, why it was fundamentally broken for anything beyond a landing page, and what the new version does differently. If you used the original script, read this before building anything serious on top of it.

---

## What the original script actually built

The first version was built around one key line in `next.config.ts`:

```ts
const nextConfig: NextConfig = {
  output: "export",
  basePath: "/frontend",
  assetPrefix: "/assets/my_app/frontend/",
};
```

`output: "export"` tells Next.js to pre-render every page into flat HTML files at build time. The shell script would then:

1. Run `npm run build` to generate an `out/` directory of static HTML/CSS/JS
2. Copy those files into Frappe's `public/` folder
3. Run a `postbuild.mjs` script that walked every HTML file and injected Jinja template variables (`{{ frappe.session.csrf_token }}`, `{{ boot | tojson }}`) before `</body>`
4. Generate `www/` Python files for each route so Frappe served them as pages

The idea was that Frappe's template engine would fill in the CSRF token and boot data at serve time, giving you something that felt dynamic.

It didn't work the way I thought.

---

## Why it failed

### Problem 1: Static export is not Server-Side Rendering

The most fundamental mistake was calling this SSR. It isn't. `output: "export"` produces static HTML. Every page is identical for every user, generated once at build time.

The Jinja injection trick (`{{ frappe.session.csrf_token }}`) does add per-request data — but only that one value, inserted as a raw string into pre-built HTML. The actual page content — the data rendered into the DOM — was frozen at build time. There was no mechanism to fetch from Frappe's database and render it into the HTML when a user requested the page.

A Google crawler hitting `/frontend/items` would see whatever was in the HTML at the last `bench build`. Not current data. Not user-specific data. Just a snapshot.

### Problem 2: Dynamic routes were impossible

With static export, Next.js must know every possible URL at build time. A route like `/frontend/items/[id]` requires `generateStaticParams` listing every item ID that exists. For a Frappe system with thousands of documents — items, customers, invoices — this is completely impractical. And if a new document was created after the last build, its URL simply 404'd.

### Problem 3: Server Actions and POST mutations couldn't work

`output: "export"` removes all server-side features. Next.js API routes don't exist. Server Actions don't exist. The `app/api/` directory is silently ignored at build time.

Any form submission, any mutation, had to go directly from the browser to Frappe's REST API — meaning the CSRF token had to live in the browser, meaning every `POST` was exposed to the client side.

### Problem 4: The CSRF token approach was wrong

The original approach tried to read the CSRF token from `document.cookie` or from a Jinja-injected `window.csrf_token`. This is incorrect because Frappe stores the CSRF token server-side in the session, not in a browser-readable cookie. `cookieStore.get("csrf_token")` returns empty. The `window.csrf_token` trick via Jinja injection only worked if you were on the exact Frappe-served HTML page and not navigating client-side.

### Problem 5: No proxy — two separate worlds

The original setup had no mechanism for Frappe and Next.js to share a request pipeline. In dev you hit `localhost:3000` for Next.js and `localhost:8000` for Frappe. They were entirely separate. Session cookies didn't cross origins. Every API call from Next.js to Frappe was a cross-origin request, needing CORS headers and browser-side credential handling.

In production, the static files were just files. There was no concept of "a request going through both systems."

---

## What the new version does differently

The new approach abandons static export entirely. Instead of pre-building HTML and hoping Jinja fills in the gaps, it runs a real Next.js Node server and routes all traffic through Frappe using a custom page renderer.

### The core idea: Frappe as a transparent proxy

Frappe has an extension point called `page_renderer`. You register a Python class that gets first look at every incoming request before Frappe's own routing runs. If your renderer's `can_render()` returns `True`, Frappe hands the request entirely to your `render()` method.

The new `proxy.py` uses this hook to intercept every request to `/frontend` and `/_next`, forward it to the Next.js Node server on port 3000, and return the response — including all headers, status codes, and body — directly to the browser.

```python
# next_js/proxy.py
class NextJSProxyRenderer(BaseRenderer):
    def can_render(self):
        return self.path.startswith(("frontend", "_next"))

    def render(self):
        conn = _nextjs_connection()
        try:
            conn.request(request.method, path, body=body, headers=forward_headers)
            resp = conn.getresponse()
            content = resp.read()
            # filter hop-by-hop headers, rewrite Location for basePath
            return Response(content, status=resp.status, headers=headers)
        finally:
            conn.close()
```

The browser only ever talks to port 8000. Port 3000 never needs to be publicly accessible. Frappe is silently forwarding.

### Real SSR: data fetched at request time

Because Next.js is now running as a Node server (not a static export), Server Components work properly. A page component can fetch from Frappe's API at the moment a user requests it, and the rendered HTML contains real, current data:

```tsx
// Runs on the Node server, not in the browser
export default async function ItemsPage() {
  const items = await getItems(); // fetches from Frappe right now
  return <ItemList items={items} />;
}
```

Google crawls this page and sees the full item list in the HTML. Every request gets fresh data. This is actual SSR.

### Auth forwarding: shared session

The proxy forwards the `Cookie` header from every request to Next.js. Inside a Server Component, `cookies()` from `next/headers` reads those forwarded cookies — including the `sid` session cookie. Next.js passes `sid` back to Frappe when fetching data server-to-server:

```tsx
import { cookies } from "next/headers";

async function getItems() {
  const cookieStore = await cookies();
  const cookieHeader = cookieStore.getAll()
    .map(c => `${c.name}=${c.value}`).join("; ");

  // Server-to-server call on localhost — no CORS, carries the user's session
  const res = await fetch("http://localhost:8000/api/resource/Item", {
    headers: { Cookie: cookieHeader },
    cache: "no-store",
  });
  return (await res.json()).data ?? [];
}
```

Frappe validates `sid` and returns data for that user. The rendered HTML is user-specific. The browser never sees this internal fetch.

### CSRF handled server-side

Server Actions handle CSRF entirely on the Node server. A dedicated Frappe whitelisted endpoint returns the current CSRF token, and the Server Action uses it immediately — it never reaches the browser:

```ts
"use server";

export async function createItemAction(_prev: ActionState, formData: FormData) {
  const cookieHeader = await getCookieHeader();
  const csrfToken = await fetchCsrfToken(cookieHeader); // server-to-server

  await fetch("http://localhost:8000/api/method/my_app.api.create_item", {
    method: "POST",
    headers: {
      Cookie: cookieHeader,
      "X-Frappe-CSRF-Token": csrfToken, // never touches the browser
    },
    body: JSON.stringify(formData),
  });
}
```

### Dynamic routes just work

Since Next.js is running as a real server, `[slug]` routes work without pre-enumeration:

```tsx
// app/items/[id]/page.tsx
export default async function ItemPage({ params }) {
  const { id } = await params;
  const item = await getItem(id);
  if (!item) notFound();
  return <ItemDetail item={item} />;
}
```

`/frontend/items/ITEM-0001` through `/frontend/items/ITEM-99999` all work. New documents are immediately accessible. No `generateStaticParams`, no rebuild required.

### One process, one port

Next.js is added to the bench `Procfile` so `bench start` starts everything together:

```
web:    bench serve --port 8000
nextjs: cd apps/my_app/frontend && npm run dev -- --port 3000
```

In development you hit `localhost:8000` for everything.

### Automatic setup on install and migrate

`after_install` and `after_migrate` Python hooks run when the app is installed on any site:

- `site_config.json` is patched with `nextjs_url` and `allowed_referrers`
- `npm install` runs if `node_modules` is missing
- The `Procfile` is patched with the Next.js entry
- A supervisor config is written for production deployments

When someone runs `bench --site newsite install-app my_app`, everything configures itself.

---

## Side-by-side comparison

| | Old approach (static export) | New approach (SSR proxy) |
|---|---|---|
| **Architecture** | Static HTML pre-built at `bench build` | Next.js Node server running alongside Frappe |
| **SSR** | No — build-time snapshots only | Yes — per-request rendering |
| **SEO** | Partial — page structure present, data frozen | Full — live data in HTML on every request |
| **Dynamic routes** | Requires listing every URL at build time | Just works — no pre-enumeration |
| **Server Actions** | Not available | Full support |
| **Shared session** | No — separate origins, CORS required | Yes — `sid` forwarded through proxy |
| **CSRF token** | Client-side via Jinja injection (fragile) | Server-side only, never reaches browser |
| **Single port in dev** | No — two separate URLs | Yes — everything through `localhost:8000` |
| **New site setup** | Manual `site_config.json` edits | Automatic via `after_install` hook |
| **Production build** | `bench build` copies static files | `NEXTJS_BUILD=1 bench build` |

---

## What to watch out for

**Port 3000 must be firewalled.** The Next.js server has no Frappe auth in front of it. Block external traffic:

```bash
sudo ufw deny 3000
sudo ufw allow from 127.0.0.1 to any port 3000
```

**HMR doesn't work through the proxy.** Python's `http.client` can't handle WebSocket upgrades. File changes won't hot-reload through Frappe — refresh the browser manually. Development-only limitation.

**`allowed_referrers` needs your production domain.** The setup script adds `http://localhost:8000`. In production add your real domain to `site_config.json`:

```json
{
  "allowed_referrers": ["http://localhost:8000", "https://yoursite.com"]
}
```

**Memory.** The Next.js Node server adds ~300–500 MB alongside Frappe's existing processes. Check available RAM before going to production on a small VPS.

---

## Quick start

### Requirements

- Node.js >= 18 (`node --version`)
- A Frappe bench with at least one site

### Setup

Run the setup script from inside your custom app directory:

```bash
cd apps/my_app
bash /path/to/setup_nextjs_frappe.sh
```

The script auto-detects your app name, site, and Frappe port. After confirming the plan it runs 13 steps:

| # | What |
|---|---|
| 0 | Checks Node ≥ 18, npm, npx, python3, git |
| 1 | Runs `create-next-app` (TypeScript + Tailwind + App Router) |
| 2 | Writes `next.config.ts` with `basePath` |
| 3 | Creates `lib/config.ts` — single source of truth for `FRAPPE_URL` |
| 4 | Creates `.env.local` and `.env.local.example` |
| 5 | Writes `proxy.py` — the HTTP proxy renderer |
| 6 | Patches `hooks.py` — `page_renderer` + lifecycle hooks |
| 7 | Writes `setup.py` — `after_install` / `after_migrate` |
| 8 | Writes `build.py` — `after_build` (production builds) |
| 9 | Writes `api.py` — whitelisted Frappe methods |
| 10 | Scaffolds sample user-management pages |
| 11 | Patches `Procfile` |
| 12 | Patches `site_config.json` |
| 13 | Clears Frappe cache |

Then:

```bash
bench start
# open http://localhost:8000/frontend
```

### Production build

```bash
NEXTJS_BUILD=1 bench build   # triggers npm run build alongside Frappe's asset build
```

---

## File map

```
apps/my_app/
├── my_app/
│   ├── proxy.py    ← intercepts /frontend + /_next, proxies to Next.js
│   ├── api.py      ← @frappe.whitelist() methods called from Next.js
│   ├── setup.py    ← after_install, after_migrate
│   ├── build.py    ← after_build (npm run build in production)
│   └── hooks.py    ← wires page_renderer + lifecycle hooks
└── frontend/
    ├── app/
    │   ├── page.tsx
    │   └── users/
    │       ├── page.tsx              ← list (Server Component)
    │       ├── actions.ts            ← Server Action (CSRF + Frappe API)
    │       ├── new/page.tsx          ← create form (useActionState)
    │       └── [username]/page.tsx   ← profile (Server Component)
    ├── lib/config.ts    ← FRAPPE_URL (server-only, never NEXT_PUBLIC_)
    ├── .env.local        ← FRAPPE_URL=http://localhost:8000
    └── next.config.ts    ← basePath: "/frontend"
```

---

## License

MIT

---

*Built by Nitish Kumar · [devlprnitish.tech](https://www.devlprnitish.tech) · [@devlprnitish](https://x.com/devlprnitish)*
