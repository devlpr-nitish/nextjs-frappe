/**
 * Server-side Frappe base URL.
 * Set FRAPPE_URL in .env.local — see .env.local.example.
 * Never use NEXT_PUBLIC_ here; this value is server-only.
 */
export const FRAPPE_URL = process.env.FRAPPE_URL ?? "http://localhost:8000";
