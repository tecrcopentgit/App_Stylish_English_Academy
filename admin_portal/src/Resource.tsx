import { useState, type FormEvent } from "react";
import { api, download } from "./api";
import { Header, Notice, State, show, useFetch, useRun, type Page, type Row } from "./ui";

export interface Field {
  name: string; label: string;
  type?: "text" | "number" | "date" | "time" | "email" | "password" | "textarea" | "checkbox" | "select" | "ref" | "multi" | "list";
  options?: (string | [string, string])[];
  ref?: { endpoint: string; label: (r: Row) => string; value?: string };
  required?: boolean;
  createOnly?: boolean;
}
export interface Action {
  label: string;
  show?: (row: Row) => boolean;
  post?: (row: Row) => [string, unknown?];
  open?: (row: Row) => void;
  file?: (row: Row) => [string, string];
}
export interface Config {
  title: string; endpoint: string; hint?: string;
  columns: [string, string, ((v: any, r: Row) => string)?][];
  fields?: Field[];
  edit?: boolean; remove?: boolean; search?: boolean; noCreate?: boolean;
  actions?: Action[];
}

function RefInput({ field, value }: { field: Field; value?: string }) {
  const { data, error } = useFetch<Page>(`${field.ref!.endpoint}?page_size=500`);
  if (!data) return <select className="field mt-1" disabled><option>{error ?? "Loading…"}</option></select>;
  return (
    <select key="loaded" name={field.name} required={field.required} defaultValue={value ?? ""} className="field mt-1">
      <option value="">Choose…</option>
      {data.results.map((r) => <option key={r.id} value={r[field.ref!.value ?? "id"]}>{field.ref!.label(r)}</option>)}
    </select>
  );
}

function Input({ field, value }: { field: Field; value: any }) {
  const common = { name: field.name, required: field.required, className: "field mt-1" };
  if (field.type === "ref") return <RefInput field={field} value={value} />;
  if (field.type === "textarea") return <textarea {...common} rows={3} defaultValue={value ?? ""} />;
  if (field.type === "list") return <textarea {...common} rows={3} placeholder="One per line" defaultValue={(value ?? []).join("\n")} />;
  if (field.type === "select" || field.type === "multi") {
    const multiple = field.type === "multi";
    return (
      <select {...common} multiple={multiple} size={multiple ? 8 : undefined} defaultValue={value ?? (multiple ? [] : "")}>
        {!multiple && <option value="">Choose…</option>}
        {field.options!.map((o) => {
          const [v, label] = Array.isArray(o) ? o : [o, o.replace(/_/g, " ")];
          return <option key={v} value={v}>{label}</option>;
        })}
      </select>
    );
  }
  if (field.type === "checkbox") return <input type="checkbox" name={field.name} defaultChecked={!!value} className="ml-2 h-5 w-5 align-middle" />;
  return <input {...common} type={field.type ?? "text"} step={field.type === "number" ? "any" : undefined} defaultValue={value ?? ""}
    autoComplete={field.type === "password" ? "new-password" : "off"} />;
}

export function RecordForm({ fields, row, onSave, onCancel }: {
  fields: Field[]; row?: Row; onSave: (body: Record<string, unknown>) => Promise<unknown>; onCancel: () => void;
}) {
  const { run, busy, message } = useRun();
  const visible = fields.filter((f) => !(row && f.createOnly));
  function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const data = new FormData(event.currentTarget);
    const body: Record<string, unknown> = {};
    for (const f of visible) {
      if (f.type === "checkbox") body[f.name] = data.has(f.name);
      else if (f.type === "multi") body[f.name] = data.getAll(f.name);
      else if (f.type === "list") body[f.name] = String(data.get(f.name) ?? "").split("\n").map((s) => s.trim()).filter(Boolean);
      else {
        const v = String(data.get(f.name) ?? "");
        // Blank optional values are left out when creating; blank dates and links become empty when editing.
        if (v !== "") body[f.name] = v;
        else if (row) body[f.name] = ["date", "ref", "number", "time"].includes(f.type ?? "") ? null : "";
      }
    }
    run(() => onSave(body));
  }
  return (
    <form onSubmit={submit} className="card mb-4">
      <div className="grid gap-3 md:grid-cols-3">
        {visible.map((f) => (
          <label key={f.name} className="text-sm font-semibold">{f.label}<Input field={f} value={row?.[f.name]} /></label>
        ))}
      </div>
      {message}
      <div className="mt-3 flex gap-2">
        <button className="btn" disabled={busy}>Save</button>
        <button type="button" className="chip" onClick={onCancel}>Cancel</button>
      </div>
    </form>
  );
}

export function Resource({ config, canWrite, header = true }: { config: Config; canWrite: boolean; header?: boolean }) {
  const [search, setSearch] = useState("");
  const [page, setPage] = useState(1);
  const [version, setVersion] = useState(0);
  const [editing, setEditing] = useState<Row | "new">();
  const reload = () => setVersion((v) => v + 1);
  const { run, message, busy } = useRun(reload);
  const query = new URLSearchParams({ page: String(page), ...(search && { search }) });
  const { data, error, loading } = useFetch<Page>(`${config.endpoint}?${query}`, version);
  const actions = config.actions ?? [];
  const writable = canWrite && !!config.fields;

  return (
    <section>
      {header && <Header title={config.title} subtitle={config.hint} />}
      <div className="mb-3 flex flex-wrap gap-2">
        {config.search && <input aria-label="Search" className="field max-w-sm" placeholder="Search" value={search}
          onChange={(e) => { setSearch(e.target.value); setPage(1); }} />}
        {writable && !config.noCreate && <button className="btn" onClick={() => setEditing("new")}>Add new</button>}
      </div>
      {editing && (
        <RecordForm key={editing === "new" ? "new" : editing.id} fields={config.fields!} row={editing === "new" ? undefined : editing}
          onCancel={() => setEditing(undefined)}
          onSave={async (body) => {
            await api(editing === "new" ? config.endpoint : `${config.endpoint}${editing.id}/`, body, editing === "new" ? "POST" : "PATCH");
            setEditing(undefined);
            reload();
          }} />
      )}
      {message}
      <State loading={loading} error={error} />
      {data && data.count === 0 && <Notice>Nothing here yet.</Notice>}
      {data && data.count > 0 && (
        <div className="card overflow-x-auto">
          <table className="w-full text-left text-sm">
            <thead><tr className="text-navy/60">{config.columns.map(([k, l]) => <th key={k} className="p-2">{l}</th>)}<th /></tr></thead>
            <tbody>
              {data.results.map((row) => (
                <tr key={row.id} className="border-t border-navy/10 align-top">
                  {config.columns.map(([k, , format]) => <td key={k} className="p-2">{format ? format(row[k], row) : show(row[k])}</td>)}
                  <td className="whitespace-nowrap p-2 text-right">
                    {actions.filter((a) => !a.show || a.show(row)).map((a) => (
                      <button key={a.label} className="chip ml-1" disabled={busy} onClick={() => {
                        if (a.open) a.open(row);
                        else if (a.file) { const [url, name] = a.file(row); run(() => download(url, name), "Downloaded."); }
                        else { const [url, body] = a.post!(row); run(() => api(url, body ?? {}, "POST"), "Done."); }
                      }}>{a.label}</button>
                    ))}
                    {writable && config.edit !== false && <button className="chip ml-1" onClick={() => setEditing(row)}>Edit</button>}
                    {writable && config.remove && <button className="chip ml-1 text-red" onClick={() => {
                      if (confirm("Delete this record?")) run(() => api(`${config.endpoint}${row.id}/`, undefined, "DELETE"), "Deleted.");
                    }}>Delete</button>}
                  </td>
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
    </section>
  );
}
