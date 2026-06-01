"use server";

import { cookies } from "next/headers";
import { redirect } from "next/navigation";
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

export interface ActionState {
  error?: string;
}

export async function createUserAction(
  _prev: ActionState,
  formData: FormData
): Promise<ActionState> {
  const first_name = (formData.get("first_name") as string)?.trim() ?? "";
  const last_name = (formData.get("last_name") as string)?.trim() ?? "";
  const email = (formData.get("email") as string)?.trim() ?? "";
  const password = (formData.get("password") as string)?.trim() ?? "";

  console.log(`[createUserAction] first_name=${first_name} email=${email}`);

  if (!first_name) return { error: "First name is required" };
  if (!email) return { error: "Email is required" };
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email))
    return { error: "Invalid email address" };

  const cookieStore = await cookies();
  const cookieHeader = cookieStore
    .getAll()
    .map((c) => `${c.name}=${c.value}`)
    .join("; ");

  const csrfToken = await fetchCsrfToken(cookieHeader);
  console.log(`[createUserAction] csrfToken=${csrfToken ? "present" : "MISSING"}`);

  const res = await fetch(`${FRAPPE_URL}/api/method/next_js.api.create_user`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Cookie: cookieHeader,
      "X-Frappe-CSRF-Token": csrfToken,
    },
    body: JSON.stringify({ first_name, last_name, email, password }),
  });

  const data = await res.json();
  console.log(`[createUserAction] Frappe response status=${res.status}`, data);

  if (!res.ok) {
    const message =
      data?.exception?.split("\n").at(-1)?.trim() ??
      data?.message ??
      "Failed to create user";
    return { error: message };
  }

  redirect(`/users/${encodeURIComponent(data.message.name)}`);
}
