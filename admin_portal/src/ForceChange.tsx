import { FormEvent, useState } from "react";
import { api } from "./api";
import { useAuth } from "./auth";

/** Shown after signing in with a starter password. Nothing else works until it is changed. */
export default function ForceChange() {
  const { logout } = useAuth();
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const form = Object.fromEntries(new FormData(event.currentTarget)) as Record<string, string>;
    if (form.password.length < 10) return setError("Use at least 10 characters.");
    if (form.password !== form.again) return setError("The two new passwords do not match.");
    setBusy(true);
    setError("");
    try {
      await api("/accounts/change-password/", { current: form.current, password: form.password });
      await logout().catch(() => {});
    } catch (e) {
      setError(e instanceof Error ? e.message : "Could not change the password.");
    } finally {
      setBusy(false);
    }
  }

  return (
    <main className="mx-auto max-w-md p-6">
      <h1 className="mb-1 text-2xl font-extrabold">Set your password</h1>
      <p className="mb-4 text-sm">You signed in with a starter password. Choose your own now, then sign in again.</p>
      <form onSubmit={submit} className="card grid gap-3">
        <label className="text-sm font-semibold">Starter password<input name="current" type="password" required className="field mt-1" autoComplete="current-password" /></label>
        <label className="text-sm font-semibold">New password (10+ characters)<input name="password" type="password" required className="field mt-1" autoComplete="new-password" /></label>
        <label className="text-sm font-semibold">Repeat new password<input name="again" type="password" required className="field mt-1" autoComplete="new-password" /></label>
        {error && <p role="alert" className="text-sm font-semibold text-red-700">{error}</p>}
        <button className="btn" disabled={busy}>Save password</button>
      </form>
    </main>
  );
}
