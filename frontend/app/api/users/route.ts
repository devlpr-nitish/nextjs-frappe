import { cookies } from "next/headers";
import { NextRequest, NextResponse } from "next/server";
import { FRAPPE_URL } from "@/lib/config";

async function fetchCsrfToken(cookieHeader: string): Promise<string> {
  const res = await fetch(
    `${FRAPPE_URL}/api/method/next_js.api.get_csrf_token`,
    { headers: { Cookie: cookieHeader } }
  );
  if (!res.ok) return "";
  const data = await res.json();
  return data.message ?? "";
}

export async function POST(request: NextRequest) {
  let body: Record<string, string>;

  try {
    body = await request.json();
  } catch {
    return NextResponse.json({ error: "Invalid JSON body" }, { status: 400 });
  }

  const { first_name, last_name, email, password } = body;

  // Basic client-side guards — Frappe will also validate server-side
  if (!first_name?.trim())
    return NextResponse.json({ error: "First name is required" }, { status: 400 });
  if (!email?.trim())
    return NextResponse.json({ error: "Email is required" }, { status: 400 });
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email.trim()))
    return NextResponse.json({ error: "Invalid email address" }, { status: 400 });

  const cookieStore = await cookies();
  const cookieHeader = cookieStore
    .getAll()
    .map((c) => `${c.name}=${c.value}`)
    .join("; ");

  const csrfToken = await fetchCsrfToken(cookieHeader);

  // Call our custom Frappe API instead of the generic /api/resource/User
  const res = await fetch(`${FRAPPE_URL}/api/method/next_js.api.create_user`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Cookie: cookieHeader,
      "X-Frappe-CSRF-Token": csrfToken,
    },
    body: JSON.stringify({
      first_name: first_name.trim(),
      last_name: last_name?.trim() ?? "",
      email: email.trim(),
      password: password?.trim() ?? "",
    }),
  });

  const data = await res.json();

  if (!res.ok) {
    // Frappe throws surface the error in data.exception or data.message
    const message =
      data?.exception?.split("\n").at(-1)?.trim() ??
      data?.message ??
      "Failed to create user";
    return NextResponse.json({ error: message }, { status: res.status });
  }

  // Whitelisted methods return their value under data.message
  return NextResponse.json({ user: data.message }, { status: 201 });
}
