import { cookies } from "next/headers";
import Link from "next/link";
import { notFound } from "next/navigation";
import { FRAPPE_URL } from "@/lib/config";

interface UserDetail {
  name: string;
  full_name: string;
  email: string;
  user_image: string | null;
  enabled: number;
  first_name: string;
  last_name: string;
  phone: string;
  mobile_no: string;
  bio: string;
  location: string;
  creation: string;
}

async function getUser(username: string): Promise<UserDetail | null> {
  const cookieStore = await cookies();
  const cookieHeader = cookieStore
    .getAll()
    .map((c) => `${c.name}=${c.value}`)
    .join("; ");

  const res = await fetch(
    `${FRAPPE_URL}/api/resource/User/${encodeURIComponent(username)}`,
    {
      headers: { Cookie: cookieHeader },
      cache: "no-store",
    }
  );

  if (res.status === 404) return null;
  if (!res.ok) return null;

  const data = await res.json();
  return data.data ?? null;
}

function Avatar({ user }: { user: UserDetail }) {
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
        className="w-24 h-24 rounded-full object-cover ring-4 ring-white dark:ring-zinc-900"
      />
    );
  }

  return (
    <div className="w-24 h-24 rounded-full bg-zinc-200 dark:bg-zinc-700 ring-4 ring-white dark:ring-zinc-900 flex items-center justify-center text-3xl font-semibold text-zinc-600 dark:text-zinc-300">
      {initials}
    </div>
  );
}

function Field({ label, value }: { label: string; value: string | null | undefined }) {
  if (!value) return null;
  return (
    <div>
      <dt className="text-xs font-medium text-zinc-400 uppercase tracking-wider">{label}</dt>
      <dd className="mt-1 text-sm text-black dark:text-white">{value}</dd>
    </div>
  );
}

export default async function UserProfilePage({
  params,
}: {
  params: Promise<{ username: string }>;
}) {
  const { username } = await params;
  const user = await getUser(decodeURIComponent(username));

  if (!user) notFound();

  const joinedDate = user.creation
    ? new Date(user.creation).toLocaleDateString("en-US", {
        year: "numeric",
        month: "long",
        day: "numeric",
      })
    : null;

  return (
    <div className="min-h-screen bg-zinc-50 dark:bg-black px-6 py-12">
      <div className="max-w-xl mx-auto">
        <Link
          href="/users"
          className="inline-flex items-center gap-1 text-sm text-zinc-500 hover:text-black dark:hover:text-white mb-8 transition-colors"
        >
          <svg
            className="w-4 h-4"
            fill="none"
            stroke="currentColor"
            viewBox="0 0 24 24"
          >
            <path
              strokeLinecap="round"
              strokeLinejoin="round"
              strokeWidth={2}
              d="M15 19l-7-7 7-7"
            />
          </svg>
          All Users
        </Link>

        <div className="bg-white dark:bg-zinc-900 border border-zinc-100 dark:border-zinc-800 rounded-xl overflow-hidden">
          {/* Header */}
          <div className="bg-zinc-100 dark:bg-zinc-800 h-24 relative">
            <div className="absolute -bottom-12 left-6">
              <Avatar user={user} />
            </div>
          </div>

          {/* Profile info */}
          <div className="pt-16 px-6 pb-6">
            <div className="flex items-start justify-between">
              <div>
                <h1 className="text-xl font-semibold text-black dark:text-white">
                  {user.full_name || user.name}
                </h1>
                <p className="text-sm text-zinc-500 mt-0.5">{user.email}</p>
              </div>
              <span
                className={`text-xs font-medium px-2.5 py-1 rounded-full ${
                  user.enabled
                    ? "bg-green-50 text-green-700 dark:bg-green-900/30 dark:text-green-400"
                    : "bg-zinc-100 text-zinc-500 dark:bg-zinc-800 dark:text-zinc-400"
                }`}
              >
                {user.enabled ? "Active" : "Disabled"}
              </span>
            </div>

            {user.bio && (
              <p className="mt-4 text-sm text-zinc-600 dark:text-zinc-400">{user.bio}</p>
            )}

            <dl className="mt-6 grid grid-cols-2 gap-4">
              <Field label="First Name" value={user.first_name} />
              <Field label="Last Name" value={user.last_name} />
              <Field label="Phone" value={user.phone} />
              <Field label="Mobile" value={user.mobile_no} />
              <Field label="Location" value={user.location} />
              <Field label="Member Since" value={joinedDate} />
            </dl>
          </div>
        </div>
      </div>
    </div>
  );
}
