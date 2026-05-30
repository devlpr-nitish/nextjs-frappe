import os
import subprocess


def after_build():
	app_dir = os.path.dirname(os.path.abspath(__file__))
	frontend_dir = os.path.abspath(os.path.join(app_dir, "..", "home"))
	if not os.path.exists(frontend_dir):
		print(f"[test_next] No frontend directory found at {frontend_dir}, skipping.")
		return
	print("[test_next] Building Next.js frontend...")
	subprocess.run(["npm", "run", "build"], cwd=frontend_dir, check=True)
	print("[test_next] Next.js build complete.")
