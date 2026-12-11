import { useState, type FormEvent } from "react";
import { Link, useSearchParams } from "react-router-dom";
import { api } from "./api";
import { useAuth } from "./auth";
import { BRAND } from "./brand";

function Frame({ title, onSubmit, children }: { title: string; onSubmit: (data: Record<string, string>) => Promise<string | void>; children: React.ReactNode }) {
  const [error, setError] = useState("");
  const [message, setMessage] = useState("");
  const [busy, setBusy] = useState(false);

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setError(""); setMessage(""); setBusy(true);
    try { setMessage((await onSubmit(Object.fromEntries(new FormData(event.currentTarget)) as Record<string, string>)) || ""); }
    catch (e) { setError((e as Error).message); }
    finally { setBusy(false); }
  }

  return (
    <main className="relative flex min-h-screen items-center justify-center overflow-hidden p-4">
      <div aria-hidden className="absolute -top-24 -right-24 h-80 w-80 rounded-full bg-orange" />
      <div aria-hidden className="absolute -bottom-32 -left-24 h-96 w-96 rounded-full bg-navy" />
      <form onSubmit={submit} className="card relative w-full max-w-md space-y-4 !p-8">
        <img src="/mark.png" alt="" className="mx-auto h-28" />
        <p className="text-center text-sm font-extrabold uppercase tracking-wide">{BRAND}</p>
        <h1 className="text-3xl font-extrabold">{title}</h1>
        {children}
        {error && <p role="alert" className="text-sm font-semibold text-red">{error}</p>}
        {message && <p role="status" className="text-sm font-semibold text-blue">{message}</p>}
        <button className="btn w-full" disabled={busy}>{busy ? "Please wait…" : title}</button>
      </form>
    </main>
  );
}

const Field = ({ label, ...props }: { label: string } & React.InputHTMLAttributes<HTMLInputElement>) => (
  <label className="block text-sm font-semibold">{label}<input required className="field mt-1" {...props} /></label>
);

export function Login() {
  const { login } = useAuth();
  return (
    <Frame title="Sign in" onSubmit={(d) => login(d.identifier, d.password)}>
      <Field label="Email or phone number" name="identifier" autoComplete="username" />
      <Field label="Password" name="password" type="password" autoComplete="current-password" />
      <Link to="/forgot-password" className="block text-sm font-semibold text-blue">Forgot password?</Link>
      <Link to="/register" className="block text-sm font-semibold text-blue">New parent or student? Create an account</Link>
    </Frame>
  );
}

export function ForgotPassword() {
  return (
    <Frame title="Send reset link" onSubmit={async (d) => (await api<{ detail: string }>("/auth/forgot-password/", d)).detail}>
      <Field label="Email" name="email" type="email" />
      <Link to="/" className="block text-sm font-semibold text-blue">Back to sign in</Link>
    </Frame>
  );
}

export function ResetPassword() {
  const [params] = useSearchParams();
  return (
    <Frame title="Set new password" onSubmit={async (d) =>
      (await api<{ detail: string }>("/auth/reset-password/", { ...d, uid: params.get("uid"), token: params.get("token") })).detail}>
      <Field label="New password" name="password" type="password" autoComplete="new-password" />
      <Link to="/" className="block text-sm font-semibold text-blue">Back to sign in</Link>
    </Frame>
  );
}

export function Register() {
  const { register } = useAuth();
  return (
    <Frame title="Create account" onSubmit={(d) => register({ ...d, phone: d.phone ?? "" })}>
      <label className="block text-sm font-semibold">I am a
        <select name="account_type" className="field mt-1"><option value="parent">Parent or guardian</option><option value="student">Student</option></select>
      </label>
      <Field label="Full name" name="full_name" autoComplete="name" />
      <Field label="Email" name="email" type="email" autoComplete="email" />
      <label className="block text-sm font-semibold">Phone (optional)<input name="phone" className="field mt-1" autoComplete="tel" /></label>
      <Field label="Password (8+ characters)" name="password" type="password" autoComplete="new-password" minLength={8} />
      <p className="text-xs text-navy/70">After creating your account, enter the student ID the academy gave you. You will see records once the academy approves.</p>
      <Link to="/" className="block text-sm font-semibold text-blue">I already have an account</Link>
    </Frame>
  );
}
