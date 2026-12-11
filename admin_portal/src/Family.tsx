import { useEffect, useState, type FormEvent } from "react";
import { api, download } from "./api";
import { useAuth } from "./auth";
import { Resource } from "./Resource";
import { Header, Notice, State, show, useFetch, useRun, type Page, type Row } from "./ui";

function razorpayScript() {
  return new Promise<void>((resolve, reject) => {
    if ((window as any).Razorpay) return resolve();
    const s = document.createElement("script");
    s.src = "https://checkout.razorpay.com/v1/checkout.js";
    s.onload = () => resolve();
    s.onerror = () => reject(new Error("Could not load the payment page."));
    document.body.appendChild(s);
  });
}

export function Fees() {
  const [version, setVersion] = useState(0);
  const reload = () => setVersion((v) => v + 1);
  const { data, error, loading } = useFetch<Page>("/invoices/?page_size=200", version);
  const { run, message, busy } = useRun();

  async function pay(invoice: Row) {
    const order = await api<any>(`/invoices/${invoice.id}/pay/`, {}, "POST");
    await razorpayScript();
    new (window as any).Razorpay({
      ...order,
      handler: (result: unknown) => run(async () => { await api("/payments/verify/", result); reload(); }, "Payment confirmed."),
    }).open();
  }

  const total = (key: string) => data?.results.filter((r) => !r.cancelled).reduce((sum, r) => sum + Number(r[key]), 0) ?? 0;
  return (
    <>
      <Header title="Fees" />
      {message}
      <State loading={loading} error={error} />
      {data && (
        <>
          <section className="mb-4 grid grid-cols-3 gap-3">
            {[["Total fees", total("amount") - total("discount")], ["Paid", total("paid")], ["Pending", total("balance")]].map(([l, v]) => (
              <div key={l} className="card"><p className="text-xl font-extrabold">Rs.{v}</p><p className="text-sm">{l}</p></div>
            ))}
          </section>
          {data.count === 0 && <Notice>No fees have been raised.</Notice>}
          {data.results.map((i) => (
            <div key={i.id} className="card mb-2 flex flex-wrap items-center gap-3">
              <div className="flex-1"><b>{i.title}</b><p className="text-sm">{i.student_label} · due {i.due_date} · balance Rs.{i.balance}</p></div>
              {Number(i.balance) > 0 && <button className="btn" disabled={busy} onClick={() => run(() => pay(i), "Complete the payment in the window.")}>Pay online</button>}
            </div>
          ))}
        </>
      )}
      <h2 className="my-3 text-lg font-extrabold">Payment history</h2>
      <Resource key={version} header={false} canWrite={false} config={{
        title: "Payments", endpoint: "/payments/",
        columns: [["invoice_label", "Fee"], ["amount", "Rs."], ["method", "Method"], ["status", "Status"], ["paid_at", "Date"]],
        actions: [{ label: "Receipt", show: (r) => r.status === "paid", file: (r) => [`/payments/${r.id}/receipt/`, "receipt.pdf"] }],
      }} />
    </>
  );
}

function Quiz({ quiz, onClose }: { quiz: { id: string; title: string }; onClose: () => void }) {
  const [attempt, setAttempt] = useState<any>();
  const [answers, setAnswers] = useState<Record<string, string>>({});
  const [result, setResult] = useState("");
  const { run, busy, message } = useRun();
  return (
    <section className="card mb-4">
      <h3 className="font-extrabold">{quiz.title}</h3>
      {!attempt && <button className="btn mt-2" disabled={busy} onClick={() => run(async () => setAttempt(await api(`/quizzes/${quiz.id}/start/`, {}, "POST")), "Timer started.")}>Start</button>}
      {attempt && !result && (
        <>
          <p className="text-sm">Submit before {new Date(attempt.ends_at).toLocaleTimeString("en-IN")}</p>
          {attempt.questions.map((q: any) => (
            <fieldset key={q.id} className="mt-3">
              <legend className="font-semibold">{q.text}</legend>
              {q.kind === "short" ? <input aria-label={q.text} className="field" onChange={(e) => setAnswers({ ...answers, [q.id]: e.target.value })} />
                : q.options.map((o: string) => <label key={o} className="mr-4"><input type="radio" name={q.id} onChange={() => setAnswers({ ...answers, [q.id]: o })} /> {o}</label>)}
            </fieldset>
          ))}
          <button className="btn mt-3" disabled={busy} onClick={() => run(async () => {
            const r = await api<any>(`/quiz-attempts/${attempt.attempt}/submit/`, { answers });
            setResult(`You scored ${r.score} of ${r.total}.${r.late ? " Time ran out." : ""}`);
          }, "")}>Submit</button>
        </>
      )}
      {result && <p className="mt-2 text-lg font-bold">{result}</p>}
      {message}
      <button className="chip mt-2" onClick={onClose}>Close</button>
    </section>
  );
}

function Course({ id, onBack }: { id: string; onBack: () => void }) {
  const { user } = useAuth();
  const [version, setVersion] = useState(0);
  const { data, error, loading } = useFetch<any>(`/courses/${id}/outline/`, version);
  const { run, message } = useRun(() => setVersion((v) => v + 1));
  const [video, setVideo] = useState("");
  const [quiz, setQuiz] = useState<any>();
  const student = user!.role === "student";

  function submit(event: FormEvent<HTMLFormElement>, assignment: string) {
    event.preventDefault();
    const answer = new FormData(event.currentTarget).get("answer");
    run(() => api(`/coursework/${assignment}/submit/`, { answer }), "Submitted.");
  }
  if (loading && !data) return <Notice>Loading…</Notice>;
  if (error) return <><Notice error>{error}</Notice><button className="chip" onClick={onBack}>Back</button></>;
  return (
    <>
      <button className="chip mb-3" onClick={onBack}>← All courses</button>
      <Header title={data.title} />
      {message}
      {video && <iframe title="Lesson video" src={video} className="mb-3 aspect-video w-full rounded-3xl" allow="encrypted-media; picture-in-picture" allowFullScreen />}
      {quiz && <Quiz key={quiz.id} quiz={quiz} onClose={() => setQuiz(undefined)} />}
      {data.modules.map((m: any) => (
        <section key={m.id} className="card mb-3">
          <h2 className="font-extrabold">{m.title}</h2>
          {m.lessons.map((l: any) => (
            <details key={l.id} className="border-t border-navy/10 py-2">
              <summary className="cursor-pointer font-semibold">{l.completed ? "✓ " : ""}{l.title}</summary>
              <p className="whitespace-pre-wrap py-2">{l.content}</p>
              <div className="flex flex-wrap gap-2">
                {l.has_video && <button className="chip" onClick={() => run(async () => setVideo((await api<{ url: string }>(`/lessons/${l.id}/playback/`)).url), "")}>Watch video</button>}
                {l.resource_url && <a className="chip" href={l.resource_url} target="_blank" rel="noreferrer">Open material</a>}
                {student && !l.completed && <button className="chip" onClick={() => run(() => api(`/lessons/${l.id}/progress/`, { completed: true }), "Lesson completed.")}>Mark complete</button>}
              </div>
            </details>
          ))}
        </section>
      ))}
      {data.quizzes.map((q: any) => <button key={q.id} className="chip mr-2" onClick={() => setQuiz(q)}>Quiz: {q.title}</button>)}
      {data.assignments.map((a: any) => (
        <form key={a.id} onSubmit={(e) => submit(e, a.id)} className="card mt-3">
          <h3 className="font-extrabold">{a.title}</h3><p>{a.instructions}</p>
          {student && <><textarea aria-label={`Answer for ${a.title}`} name="answer" required rows={4} className="field my-2" /><button className="btn">Submit</button></>}
        </form>
      ))}
    </>
  );
}

export function Learn() {
  const { user } = useAuth();
  const [open, setOpen] = useState("");
  const { data, error, loading } = useFetch<Page>("/courses/?page_size=200");
  const { run, message } = useRun();
  if (open) return <Course id={open} onBack={() => setOpen("")} />;
  const tones = ["bg-orange", "bg-blue text-white", "bg-sun", "bg-plum text-white", "bg-navy text-white"];
  return (
    <>
      <Header title="Courses" />
      {message}
      <State loading={loading} error={error} />
      {data?.count === 0 && <Notice>No courses are published yet.</Notice>}
      <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
        {data?.results.map((c, i) => (
          <article key={c.id} className={`rounded-3xl p-5 ${tones[i % tones.length]}`}>
            <h2 className="text-xl font-extrabold">{c.title}</h2>
            <p className="text-sm">{show(c.level)} · {c.mode} · {Number(c.price) ? `Rs.${c.price}` : "Free"}</p>
            <p className="my-2 line-clamp-3">{c.description}</p>
            <button className="chip !bg-white !text-navy" onClick={() => setOpen(c.id)}>Open</button>
            {user!.role === "student" && c.mode !== "offline" && <button className="chip ml-2 !bg-white !text-navy" onClick={() => run(() => api(`/courses/${c.id}/enrol/`, {}, "POST"))}>Enrol</button>}
          </article>
        ))}
      </div>
    </>
  );
}

export function Finance() {
  const [from, setFrom] = useState("");
  const [to, setTo] = useState("");
  const query = new URLSearchParams({ ...(from && { from }), ...(to && { to }) });
  const { data, error, loading } = useFetch<any>(`/finance/summary/?${query}`);
  const { run, message } = useRun();
  return (
    <>
      <Header title="Finance" subtitle="Outstanding fees are the total today, whatever dates you choose." />
      <div className="mb-3 flex flex-wrap items-end gap-2">
        <label className="text-sm font-semibold">From<input type="date" className="field" value={from} onChange={(e) => setFrom(e.target.value)} /></label>
        <label className="text-sm font-semibold">To<input type="date" className="field" value={to} onChange={(e) => setTo(e.target.value)} /></label>
        <button className="chip" onClick={() => run(() => download(`/finance/export/?${query}`, "finance.xlsx"), "Downloaded.")}>Excel</button>
        <button className="chip" onClick={() => run(() => download(`/finance/export/?${query}&type=pdf`, "finance.pdf"), "Downloaded.")}>PDF</button>
      </div>
      {message}
      <State loading={loading} error={error} />
      {data && (
        <div className="grid grid-cols-2 gap-3 lg:grid-cols-4">
          {[["Total income", data.income], ["Total expenses", data.expenses], ["Net balance", data.net], ["Outstanding fees", data.outstanding], ["Fees collected", data.fees_collected], ["Other income", data.other_income], ["Salaries", data.salary]].map(([l, v]) => (
            <div key={l} className="card"><p className="text-xl font-extrabold">Rs.{v}</p><p className="text-sm">{l}</p></div>
          ))}
          <div className="card col-span-full">
            <h2 className="font-extrabold">Expenses by category</h2>
            {Object.entries(data.expense_categories).map(([k, v]) => <p key={k}>{k.replace(/_/g, " ")}: Rs.{String(v)}</p>)}
          </div>
        </div>
      )}
    </>
  );
}

export function Assistant() {
  const [turns, setTurns] = useState<{ me: boolean; text: string }[]>([]);
  const [conversation, setConversation] = useState<string>();
  const { run, busy, message } = useRun();
  function ask(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const form = event.currentTarget;
    const text = String(new FormData(form).get("q"));
    run(async () => {
      const reply = await api<any>("/ai/chat/", { message: text, conversation });
      setConversation(reply.conversation);
      setTurns((t) => [...t, { me: true, text }, { me: false, text: reply.answer }]);
      form.reset();
    }, "");
  }
  return (
    <>
      <Header title="Assistant" subtitle="Answers are AI-generated. Check important facts." />
      {turns.map((t, i) => <p key={i} className={`mb-2 max-w-2xl whitespace-pre-wrap rounded-3xl p-4 ${t.me ? "ml-auto bg-navy text-white" : "bg-white"}`}>{t.text}</p>)}
      {message}
      <form onSubmit={ask} className="flex gap-2"><input name="q" aria-label="Question" required maxLength={2000} className="field" placeholder="Ask a question" /><button className="btn" disabled={busy}>Send</button></form>
    </>
  );
}

export function Account() {
  const { user, logout } = useAuth();
  const family = ["student", "parent"].includes(user!.role ?? "");
  const staff = !family;
  const [version, setVersion] = useState(0);
  const { data } = useFetch<any>("/notification-preferences/", version);
  const { run, message } = useRun(() => setVersion((v) => v + 1));
  const [token, setToken] = useState("");
  useEffect(() => setToken(""), [version]);

  function password(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const body = Object.fromEntries(new FormData(event.currentTarget));
    run(async () => { await api("/accounts/change-password/", body); await logout().catch(() => {}); });
  }
  return (
    <>
      <Header title="My account" subtitle={`${user!.full_name} · ${user!.role_name}`} />
      {message}
      {staff && (
        <section className="card mb-3 flex gap-2">
          <button className="btn" onClick={() => run(() => api("/staff-attendance/check-in/", {}, "POST"))}>Check in</button>
          <button className="chip" onClick={() => run(() => api("/staff-attendance/check-out/", {}, "POST"))}>Check out</button>
        </section>
      )}
      {user!.role === "student" && (
        <section className="card mb-3">
          <label className="text-sm font-semibold">Class check-in code<input className="field my-2" value={token} onChange={(e) => setToken(e.target.value)} /></label>
          <button className="btn" onClick={() => run(() => api("/attendance/qr/", { token: token.trim() }), "You are marked present.")}>Check in to class</button>
        </section>
      )}
      {family && (
        <form className="card mb-3 grid gap-2 md:grid-cols-4" onSubmit={(e) => {
          e.preventDefault();
          const f = new FormData(e.currentTarget);
          run(() => api("/access-requests/", { student_code: f.get("student_code"), relation: f.get("relation") ?? "self" }));
        }}>
          <input name="student_code" required placeholder="Student ID from the academy" aria-label="Student ID" className="field" />
          {user!.role === "parent" && <select name="relation" aria-label="Relationship" className="field"><option value="mother">Mother</option><option value="father">Father</option><option value="guardian">Guardian</option></select>}
          <button className="btn">Ask to link student</button>
        </form>
      )}
      <form onSubmit={password} className="card mb-3 grid gap-2 md:grid-cols-3">
        <input name="current" type="password" required placeholder="Current password" aria-label="Current password" className="field" />
        <input name="password" type="password" required placeholder="New password" aria-label="New password" className="field" />
        <button className="btn">Change password</button>
      </form>
      {data && (
        <section className="card">
          <h2 className="font-extrabold">Notifications I receive</h2>
          {data.available.map((c: string) => (
            <label key={c} className="mr-4 inline-block capitalize"><input type="checkbox" checked={!data.muted_categories.includes(c)} onChange={(e) =>
              run(() => api("/notification-preferences/", { muted_categories: e.target.checked ? data.muted_categories.filter((x: string) => x !== c) : [...data.muted_categories, c] }))} /> {c}</label>
          ))}
        </section>
      )}
    </>
  );
}

export function Inbox() {
  return <Resource canWrite={false} config={{
    title: "Notifications", endpoint: "/notifications/",
    columns: [["created_at", "Date"], ["title", "Title"], ["body", "Message"], ["read_at", "Read"]],
    actions: [{ label: "Mark read", show: (r) => !r.read_at, post: (r) => [`/notifications/${r.id}/read/`] }],
  }} />;
}

export function Tools() {
  const { user } = useAuth();
  const { run, message, busy } = useRun();
  const has = (c: string) => user!.permissions.includes(c);
  return (
    <>
      <Header title="Account tools" />
      {message}
      {has("students.manage") && <StudentLogin run={run} busy={busy} />}
      {(has("staff.manage") || has("students.manage") || has("parents.manage")) && (
        <form className="card mb-3 grid gap-2 md:grid-cols-4" onSubmit={(e) => {
          e.preventDefault();
          const f = new FormData(e.currentTarget);
          run(() => api("/accounts/status/", { identifier: f.get("identifier"), is_active: f.get("state"), ...(f.get("password") ? { password: f.get("password") } : {}) }));
        }}>
          <input name="identifier" required placeholder="Email or phone of account" aria-label="Account" className="field" />
          <select name="state" aria-label="State" className="field"><option value="true">Active</option><option value="false">Deactivated</option></select>
          <input name="password" type="password" placeholder="New password (optional)" aria-label="New password" className="field" />
          <button className="btn" disabled={busy}>Update account</button>
        </form>
      )}
      {has("notifications.send") && (
        <form className="card grid gap-2 md:grid-cols-4" onSubmit={(e) => {
          e.preventDefault();
          const body = Object.fromEntries(new FormData(e.currentTarget));
          run(async () => {
            const out = await api<any[]>("/whatsapp/send/", body);
            return { detail: out.map((r) => `${r.status}${r.error ? `: ${r.error}` : ""}. Manual option: ${r.manual_link}`).join(" | ") };
          });
        }}>
          <input name="student_code" required placeholder="Student ID" aria-label="Student ID" className="field" />
          <input name="template" required placeholder="Approved template name" aria-label="Template" className="field" />
          <input name="parameters" placeholder="Values separated by |" aria-label="Values" className="field" />
          <button className="btn" disabled={busy}>Send WhatsApp</button>
        </form>
      )}
    </>
  );
}

function StudentLogin({ run, busy }: { run: (w: () => Promise<unknown>) => Promise<boolean>; busy: boolean }) {
  const { data } = useFetch<Page>("/students/?page_size=500");
  return (
    <form className="card mb-3 grid gap-2 md:grid-cols-4" onSubmit={(e) => {
      e.preventDefault();
      const f = Object.fromEntries(new FormData(e.currentTarget));
      run(() => api(`/students/${f.student}/create-login/`, { email: f.email, phone: f.phone, password: f.password }));
    }}>
      <select name="student" required aria-label="Student" className="field"><option value="">Student needing a sign-in</option>{data?.results.map((s) => <option key={s.id} value={s.id}>{s.student_code} {s.full_name}</option>)}</select>
      <input name="email" type="email" placeholder="Email" aria-label="Email" className="field" />
      <input name="phone" placeholder="or phone" aria-label="Phone" className="field" />
      <input name="password" type="password" required placeholder="Temporary password" aria-label="Password" className="field" />
      <button className="btn md:col-start-4" disabled={busy}>Create student sign-in</button>
    </form>
  );
}
