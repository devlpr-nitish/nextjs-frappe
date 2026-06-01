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
  const cookieHeader = cookieStore
    .getAll()
    .map((c) => `${c.name}=${c.value}`)
    .join("; ");

  const url =
    `${FRAPPE_URL}/api/resource/User` +
    `?fields=["name","full_name","email","user_image","enabled"]` +
    `&filters=[["enabled","=",1]]` +
    `&limit_page_length=50` +
    `&order_by=full_name asc`;

  const res = await fetch(url, {
    headers: { Cookie: cookieHeader },
    cache: "no-store",
  });

  if (!res.ok) return [];
  const data = await res.json();
  return data.data ?? [];
}

function Avatar({ user }: { user: User }) {
  const initials = (user.full_name || user.name)
    .split(" ")
    .slice(0, 2)
    .map((w: string) => w[0])
    .join("")
    .toUpperCase();

  if (user.user_image) {
    return (
      <img
        src={`${FRAPPE_URL}${user.user_image}`}
        alt={user.full_name}
        className="w-14 h-14 rounded-full object-cover"
      />
    );
  }

  return (
    <div className="w-14 h-14 rounded-full bg-zinc-200 dark:bg-zinc-700 flex items-center justify-center text-lg font-semibold text-zinc-600 dark:text-zinc-300">
      {initials}
    </div>
  );
}

export default async function UsersPage() {
  const users = await getUsers();

  return (
    <div className="min-h-screen bg-zinc-50 dark:bg-black px-6 py-12">
      <div className="max-w-3xl mx-auto">
        <div className="flex items-center justify-between mb-8">
          <h1 className="text-2xl font-semibold text-black dark:text-white">
            Users
          </h1>
          <Link
            href="/users/new"
            className="inline-flex items-center gap-2 px-4 py-2 rounded-full bg-black dark:bg-white text-white dark:text-black text-sm font-medium hover:bg-zinc-800 dark:hover:bg-zinc-100 transition-colors"
          >
            <svg className="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24">
              <path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M12 4v16m8-8H4" />
            </svg>
            New User
          </Link>
        </div>

        {users.length === 0 ? (
          <p className="text-zinc-500">No users found. Make sure you are logged in.</p>
        ) : (
          <ul className="divide-y divide-zinc-100 dark:divide-zinc-800 border border-zinc-100 dark:border-zinc-800 rounded-xl bg-white dark:bg-zinc-900">
            {users.map((user) => (
              <li key={user.name}>
                <Link
                  href={`/users/${encodeURIComponent(user.name)}`}
                  className="flex items-center gap-4 px-5 py-4 hover:bg-zinc-50 dark:hover:bg-zinc-800 transition-colors"
                >
                  <Avatar user={user} />
                  <div className="flex-1 min-w-0">
                    <p className="font-medium text-black dark:text-white truncate">
                      {user.full_name || user.name}
                    </p>
                    <p className="text-sm text-zinc-500 truncate">{user.email}</p>
                  </div>
                  <svg
                    className="w-4 h-4 text-zinc-400 shrink-0"
                    fill="none"
                    stroke="currentColor"
                    viewBox="0 0 24 24"
                  >
                    <path
                      strokeLinecap="round"
                      strokeLinejoin="round"
                      strokeWidth={2}
                      d="M9 5l7 7-7 7"
                    />
                  </svg>
                </Link>
              </li>
            ))}
          </ul>
        )}
      </div>
    </div>
  );
}
