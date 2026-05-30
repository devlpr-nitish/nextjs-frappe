import { readFileSync, writeFileSync, mkdirSync, rmSync, readdirSync, statSync } from "fs";
import { fileURLToPath } from "url";
import { dirname, join, relative } from "path";

const __dirname = dirname(fileURLToPath(import.meta.url));
const publicFrontend = join(__dirname, "../../test_next/public/home");
const wwwDir        = join(__dirname, "../../test_next/www");
const wwwFrontendDir = join(wwwDir, "home");

const SKIP = new Set(["404.html", "_not-found.html"]);

const frappeBootScript = `  <script>
    window.csrf_token = '{{ frappe.session.csrf_token }}';
    window.frappe_boot = {{ boot | tojson }};
  </script>\n`;

const sharedPyContent = `from test_next.page_context import get_context, no_cache  # noqa: F401\n`;

function injectBoot(html) {
  return html.replace("</body>", `${frappeBootScript}</body>`);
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
    return { htmlPath: join(wwwDir, "home.html"), pyPath: null };
  }

  const pageName = dirSegments.pop();
  const subDir   = join(wwwFrontendDir, ...dirSegments);
  mkdirSync(subDir, { recursive: true });
  return {
    htmlPath: join(subDir, `${pageName}.html`),
    pyPath:   join(subDir, `${pageName}.py`),
  };
}

// Wipe stale generated files on every build
rmSync(wwwFrontendDir, { recursive: true, force: true });
mkdirSync(wwwFrontendDir, { recursive: true });
writeFileSync(
  join(wwwFrontendDir, "__init__.py"),
  `from test_next.page_context import get_context, no_cache  # noqa: F401\n`
);

let count = 0;
for (const relPath of walkHtml(publicFrontend)) {
  const html = injectBoot(readFileSync(join(publicFrontend, relPath), "utf-8"));
  const { htmlPath, pyPath } = resolveWwwPaths(relPath);

  writeFileSync(htmlPath, html);
  if (pyPath) writeFileSync(pyPath, sharedPyContent);

  count++;
  console.log(`✓ ${relPath} → ${htmlPath.replace(wwwDir + "/", "www/")}`);
}
console.log(`✓ Generated ${count} page(s)`);
