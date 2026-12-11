import { useState } from "react";
import { api } from "./api";
import { Resource, type Config } from "./Resource";
import { Header, Notice, State, useFetch, useRun, type Row } from "./ui";

const batch = { name: "batch", label: "Batch", type: "ref" as const, required: true, ref: { endpoint: "/batches/", label: (r: Row) => `${r.course_label} / ${r.name}` } };

function Roster({ session, onClose }: { session: Row; onClose: () => void }) {
  const { data, error, loading } = useFetch<any[]>(`/sessions/${session.id}/roster/`);
  const [edits, setEdits] = useState<Record<string, any>>({});
  const [code, setCode] = useState("");
  const { run, busy, message } = useRun();
  const set = (id: string, key: string, value: unknown) => setEdits((e) => ({ ...e, [id]: { ...e[id], [key]: value } }));
  const value = (r: any, key: string) => edits[r.student]?.[key] ?? r[key] ?? "";
  return (
    <section className="card mb-4">
      <h2 className="text-lg font-extrabold">{session.topic} · {session.date}</h2>
      <State loading={loading} error={error} />
      {data?.length === 0 && <Notice>No students are enrolled in this batch.</Notice>}
      {data?.map((r) => (
        <div key={r.student} className="flex flex-wrap items-center gap-2 border-t border-navy/10 py-2">
          <span className="min-w-40 flex-1 font-semibold">{r.name} <small>{r.code}</small></span>
          <select aria-label={`Attendance ${r.name}`} className="field !w-32" disabled={!!r.status} value={value(r, "status")} onChange={(e) => set(r.student, "status", e.target.value)}>
            <option value="">Attendance</option>{["present", "absent", "late", "leave"].map((s) => <option key={s}>{s}</option>)}
          </select>
          <select aria-label={`Participation ${r.name}`} className="field !w-36" value={value(r, "participation")} onChange={(e) => set(r.student, "participation", e.target.value)}>
            <option value="">Participation</option>{[1, 2, 3, 4, 5].map((s) => <option key={s}>{s}</option>)}
          </select>
          <label className="text-sm"><input type="checkbox" checked={!!value(r, "homework_done")} onChange={(e) => set(r.student, "homework_done", e.target.checked)} /> Homework done</label>
          <input aria-label={`Remarks ${r.name}`} className="field !w-48" placeholder="Remarks" value={value(r, "remarks")} onChange={(e) => set(r.student, "remarks", e.target.value)} />
        </div>
      ))}
      {message}
      <div className="mt-3 flex flex-wrap gap-2">
        <button className="btn" disabled={busy} onClick={() => run(() => api(`/sessions/${session.id}/mark/`, {
          rows: (data ?? []).map((r) => ({ student: r.student, status: value(r, "status"), participation: value(r, "participation") || null, homework_done: !!value(r, "homework_done"), remarks: value(r, "remarks") })),
        }), "Saved. To change saved attendance, use Attendance corrections.")}>Save</button>
        <button className="chip" onClick={() => run(async () => setCode((await api<{ token: string }>(`/sessions/${session.id}/qr/`)).token), "Share this code with the class. It lasts 10 minutes.")}>Check-in code</button>
        <button className="chip" onClick={onClose}>Close</button>
      </div>
      {code && <textarea aria-label="Check-in code" readOnly className="field mt-2 text-xs" value={code} />}
    </section>
  );
}

export function Classes() {
  const [open, setOpen] = useState<Row>();
  const [version, setVersion] = useState(0);
  const config: Config = {
    title: "Classes", endpoint: "/sessions/",
    columns: [["date", "Date"], ["batch_label", "Batch"], ["topic", "Topic"], ["homework", "Homework"]],
    fields: [batch, { name: "date", label: "Date", type: "date", required: true }, { name: "topic", label: "Topic taught", required: true }, { name: "activities", label: "Activities", type: "textarea" }, { name: "homework", label: "Homework", type: "textarea" }],
  };
  return (
    <>
      <Header title="Classes" subtitle="Add a class, then open it to mark attendance and daily activity." />
      {open && <Roster key={open.id} session={open} onClose={() => { setOpen(undefined); setVersion(version + 1); }} />}
      <Resource key={version} header={false} canWrite config={{ ...config, actions: [{ label: "Open", open: setOpen }] }} />
    </>
  );
}

function Marks({ assessment, onClose }: { assessment: Row; onClose: () => void }) {
  const url = `/assessments/${assessment.id}/marks/`;
  const { data, error, loading } = useFetch<any[]>(url);
  const [edits, setEdits] = useState<Record<string, any>>({});
  const { run, busy, message } = useRun();
  const value = (r: any, key: string) => edits[r.student]?.[key] ?? r[key] ?? "";
  const set = (id: string, key: string, v: string) => setEdits((e) => ({ ...e, [id]: { ...e[id], [key]: v } }));
  return (
    <section className="card mb-4">
      <h2 className="text-lg font-extrabold">{assessment.title} · out of {assessment.max_marks}</h2>
      <State loading={loading} error={error} />
      {data?.map((r) => (
        <div key={r.student} className="flex flex-wrap items-center gap-2 border-t border-navy/10 py-2">
          <span className="min-w-40 flex-1 font-semibold">{r.name} <small>{r.code}</small></span>
          <input aria-label={`Marks ${r.name}`} type="number" min={0} max={assessment.max_marks} step="any" className="field !w-28" value={value(r, "marks")} onChange={(e) => set(r.student, "marks", e.target.value)} />
          <input aria-label={`Remarks ${r.name}`} className="field !w-64" placeholder="Remarks" value={value(r, "remarks")} onChange={(e) => set(r.student, "remarks", e.target.value)} />
        </div>
      ))}
      {message}
      <div className="mt-3 flex gap-2">
        <button className="btn" disabled={busy} onClick={() => run(() => api(url, { rows: (data ?? []).map((r) => ({ student: r.student, marks: value(r, "marks"), remarks: value(r, "remarks") })) }), "Marks saved. Earlier values are kept in history.")}>Save marks</button>
        <button className="chip" onClick={onClose}>Close</button>
      </div>
    </section>
  );
}

export function Assessments() {
  const [open, setOpen] = useState<Row>();
  return (
    <>
      <Header title="Assessments" />
      {open && <Marks key={open.id} assessment={open} onClose={() => setOpen(undefined)} />}
      <Resource header={false} canWrite config={{
        title: "Assessments", endpoint: "/assessments/",
        columns: [["date", "Date"], ["batch_label", "Batch"], ["title", "Title"], ["skill", "Skill"], ["max_marks", "Out of"]],
        fields: [batch, { name: "title", label: "Title", required: true }, { name: "skill", label: "Skill", type: "select", required: true, options: ["grammar", "vocabulary", "reading", "writing", "listening", "speaking", "pronunciation", "communication", "confidence", "examination"] }, { name: "date", label: "Date", type: "date", required: true }, { name: "max_marks", label: "Maximum marks", type: "number", required: true }],
        actions: [{ label: "Enter marks", open: setOpen }],
      }} />
    </>
  );
}
