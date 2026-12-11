import { useState, type FormEvent } from "react";
import { api } from "./api";
import { useAuth } from "./auth";
import { Header, Notice, useFetch } from "./ui";

interface Page<T> { count: number; next: string | null; results: T[]; }
type Row = Record<string, string | null> & { id: string };

function List({ path, columns, chips, version = 0 }: { path: string; columns: [string, string][]; chips?: string[]; version?: number }) {
  const [search, setSearch] = useState("");
  const [status, setStatus] = useState("");
  const [page, setPage] = useState(1);
  const query = new URLSearchParams({ page: String(page), ...(search && { search }), ...(status && { status }) });
  const { data, error, loading } = useFetch<Page<Row>>(`${path}?${query}`, version);

  return (
    <>
      <input aria-label="Search" className="field mb-3 max-w-md" placeholder="Search name or ID"
        value={search} onChange={(e) => { setSearch(e.target.value); setPage(1); }} />
      {chips && (
        <div className="mb-4 flex flex-wrap gap-2">
          {["", ...chips].map((c) => (
            <button key={c} aria-pressed={status === c} className={`chip capitalize ${status === c ? "chip-on" : ""}`}
              onClick={() => { setStatus(c); setPage(1); }}>{c || "all"}</button>
          ))}
        </div>
      )}
      {loading && <Notice>Loading…</Notice>}
      {error && <Notice error>{error}</Notice>}
      {data && data.count === 0 && <Notice>No records found.</Notice>}
      {data && data.count > 0 && (
        <div className="card overflow-x-auto">
          <table className="w-full text-left text-sm">
            <thead><tr className="text-navy/60">{columns.map(([k, label]) => <th key={k} className="p-3">{label}</th>)}</tr></thead>
            <tbody>
              {data.results.map((row) => (
                <tr key={row.id} className="border-t border-navy/10">
                  {columns.map(([k]) => <td key={k} className="p-3">{row[k]?.replace("_", " ") ?? "—"}</td>)}
                </tr>
              ))}
            </tbody>
          </table>
          <div className="mt-3 flex items-center justify-between text-sm">
            <span>{data.count} total, page {page}</span>
            <span className="flex gap-2">
              <button className="chip disabled:opacity-40" disabled={page === 1} onClick={() => setPage(page - 1)}>Previous</button>
              <button className="chip disabled:opacity-40" disabled={!data.next} onClick={() => setPage(page + 1)}>Next</button>
            </span>
          </div>
        </div>
      )}
    </>
  );
}

function AdmitForm({ onDone }: { onDone: () => void }) {
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setBusy(true); setError("");
    try { await api("/students/", Object.fromEntries(new FormData(event.currentTarget))); onDone(); }
    catch (e) { setError((e as Error).message); }
    finally { setBusy(false); }
  }

  return (
    <form onSubmit={submit} className="card mb-4 grid gap-3 md:grid-cols-4">
      <label className="text-sm font-semibold">Student ID<input name="student_code" required maxLength={20} className="field mt-1" /></label>
      <label className="text-sm font-semibold">Full name<input name="full_name" required className="field mt-1" /></label>
      <label className="text-sm font-semibold">Phone<input name="phone" maxLength={16} className="field mt-1" /></label>
      <label className="text-sm font-semibold">Admission date<input name="admission_date" type="date" required className="field mt-1" /></label>
      {error && <p role="alert" className="text-sm font-semibold text-red md:col-span-4">{error}</p>}
      <button className="btn md:col-start-4" disabled={busy}>Save student</button>
    </form>
  );
}

export function Students() {
  const { user } = useAuth();
  const [open, setOpen] = useState(false);
  const [version, setVersion] = useState(0);
  const canManage = user?.permissions.includes("students.manage");
  return (
    <>
      <Header title="Students">
        {canManage && <button className="btn mt-3" onClick={() => setOpen(!open)}>{open ? "Close" : "Admit student"}</button>}
      </Header>
      {open && <AdmitForm onDone={() => { setOpen(false); setVersion(version + 1); }} />}
      <List path="/students/" version={version} chips={["active", "enquiry", "suspended", "inactive", "completed"]}
        columns={[["student_code", "ID"], ["full_name", "Name"], ["admission_date", "Admitted"], ["status", "Status"]]} />
    </>
  );
}
