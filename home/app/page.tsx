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
