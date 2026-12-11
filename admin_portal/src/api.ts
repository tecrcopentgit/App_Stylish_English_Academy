const BASE = (import.meta.env.VITE_API_URL ?? "") + "/api/v1";
const KEY = "sea.refresh";

// The access token stays in memory. The refresh token lasts for this tab only.
let access: string | null = null;
let refreshing: Promise<boolean> | null = null;

export class ApiError extends Error {
  constructor(public status: number, message: string) { super(message); }
}

function describe(detail: unknown): string {
  if (typeof detail === "string") return detail;
  if (Array.isArray(detail)) return detail.map(describe).join(" ");
  if (detail && typeof detail === "object")
    return Object.entries(detail).map(([k, v]) =>
      k === "non_field_errors" ? describe(v) : `${k.replace(/_/g, " ")}: ${describe(v)}`).join(" ");
  return "Something went wrong.";
}

function send(path: string, init: RequestInit) {
  const headers: Record<string, string> = { "Content-Type": "application/json" };
  if (access) headers.Authorization = `Bearer ${access}`;
  return fetch(BASE + path, { ...init, headers });
}

export function setTokens(tokens: { access: string; refresh: string } | null) {
  access = tokens?.access ?? null;
  if (tokens) sessionStorage.setItem(KEY, tokens.refresh);
  else sessionStorage.removeItem(KEY);
}

export const storedRefresh = () => sessionStorage.getItem(KEY);

/** Single flight: refresh tokens rotate, so two parallel refreshes would log the user out. */
export function refreshSession(): Promise<boolean> {
  refreshing ??= (async () => {
    const refresh = storedRefresh();
    if (!refresh) return false;
    const res = await send("/auth/refresh/", { method: "POST", body: JSON.stringify({ refresh }) });
    if (!res.ok) { if (res.status === 401) setTokens(null); return false; }
    setTokens(await res.json());
    return true;
  })().finally(() => { refreshing = null; });
  return refreshing;
}

export async function api<T>(path: string, body?: unknown, method = body ? "POST" : "GET"): Promise<T> {
  const init = { method, body: body ? JSON.stringify(body) : undefined };
  let res = await send(path, init);
  if (res.status === 401 && !path.startsWith("/auth/login") && (await refreshSession())) res = await send(path, init);
  const data = res.status === 204 ? null : await res.json().catch(() => null);
  if (!res.ok) throw new ApiError(res.status, describe(data?.error?.detail ?? data?.detail));
  return data as T;
}

export async function download(path: string, filename: string) {
  let res = await send(path, {});
  if (res.status === 401 && (await refreshSession())) res = await send(path, {});
  if (!res.ok) {
    const data = await res.json().catch(() => null);
    throw new ApiError(res.status, describe(data?.error?.detail));
  }
  const link = document.createElement("a");
  link.href = URL.createObjectURL(await res.blob());
  link.download = filename;
  link.click();
  URL.revokeObjectURL(link.href);
}
