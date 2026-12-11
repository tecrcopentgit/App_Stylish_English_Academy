import { useEffect, useState, type ReactNode } from "react";
import { api } from "./api";

export function useFetch<T>(path: string, version = 0) {
  const [state, set] = useState<{ data?: T; error?: string; loading: boolean }>({ loading: true });
  useEffect(() => {
    let current = true;
    set({ loading: true });
    api<T>(path).then(
      (data) => current && set({ data, loading: false }),
      (e: Error) => current && set({ error: e.message, loading: false }),
    );
    return () => { current = false; };
  }, [path, version]);
  return state;
}

/** Page heading with the curved colour blocks in the corner. */
export function Header({ title, subtitle, children }: { title: string; subtitle?: string; children?: ReactNode }) {
  return (
    <header className="relative mb-6 overflow-hidden rounded-3xl bg-white p-6 pr-36 shadow-sm">
      <div aria-hidden className="absolute -top-10 right-0 h-32 w-32 rounded-bl-[4rem] bg-orange" />
      <div aria-hidden className="absolute -bottom-10 right-0 h-20 w-20 rounded-tl-[3rem] bg-plum" />
      <h1 className="text-3xl font-extrabold">{title}</h1>
      {subtitle && <p className="mt-1 text-navy/70">{subtitle}</p>}
      {children}
    </header>
  );
}

export function Notice({ children, error }: { children: ReactNode; error?: boolean }) {
  return <p role={error ? "alert" : "status"} className={`card ${error ? "text-red" : "text-navy/70"}`}>{children}</p>;
}

export type Row = Record<string, any> & { id: string };
export interface Page<T = Row> { count: number; next: string | null; results: T[]; }

/** Runs a server action and shows its outcome. */
export function useRun(after?: () => void) {
  const [note, setNote] = useState<{ text: string; bad?: boolean }>();
  const [busy, setBusy] = useState(false);
  async function run(work: () => Promise<unknown>, done = "Saved.") {
    setBusy(true);
    setNote(undefined);
    try {
      const out = (await work()) as { detail?: string } | undefined;
      setNote({ text: out?.detail ?? done });
      after?.();
      return true;
    } catch (e) {
      setNote({ text: (e as Error).message, bad: true });
      return false;
    } finally {
      setBusy(false);
    }
  }
  const message = note && (
    <p role={note.bad ? "alert" : "status"} className={`card mb-3 text-sm font-semibold ${note.bad ? "text-red" : "text-blue"}`}>{note.text}</p>
  );
  return { run, busy, message };
}

export function State({ loading, error }: { loading: boolean; error?: string }) {
  if (loading) return <Notice>Loading…</Notice>;
  return error ? <Notice error>{error}</Notice> : null;
}

export const show = (value: unknown): string =>
  value === null || value === undefined || value === "" ? "—"
    : typeof value === "boolean" ? (value ? "Yes" : "No")
    : Array.isArray(value) ? value.join(", ")
    : /^\d{4}-\d\d-\d\dT/.test(String(value)) ? new Date(String(value)).toLocaleString("en-IN")
    : String(value);
