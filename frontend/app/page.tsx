import type { Metadata } from "next";

export const metadata: Metadata = {
  title: "Next.js + Frappe",
  description:
    "Next.js SSR running inside a Frappe bench — one port, no Nginx, " +
    "shared session, Server Actions with CSRF handled server-side.",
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
