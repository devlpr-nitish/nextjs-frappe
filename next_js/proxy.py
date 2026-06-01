import http.client
import urllib.parse

import frappe
from frappe.website.page_renderers.base_renderer import BaseRenderer
from werkzeug.wrappers import Response

NEXTJS_BASEPATH = "/frontend"
_PROXY_PREFIXES = ("frontend", "_next")


def _nextjs_connection() -> "http.client.HTTPConnection":
    url = frappe.conf.get("nextjs_url", "http://localhost:3000")
    parsed = urllib.parse.urlparse(url)
    return http.client.HTTPConnection(
        parsed.hostname, parsed.port or 80, timeout=30
    )

# Hop-by-hop headers must not be forwarded to the browser.
# content-encoding is also stripped because http.client decompresses bodies.
_SKIP_RESPONSE_HEADERS = frozenset(
    {"transfer-encoding", "connection", "keep-alive", "content-encoding"}
)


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
                # Next.js redirect() does not prepend basePath to Location/
                # x-action-redirect; add it here so the browser lands at the
                # correct proxied URL.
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
