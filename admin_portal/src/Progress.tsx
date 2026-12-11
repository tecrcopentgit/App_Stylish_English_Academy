import { useState } from "react";
import { Bar, BarChart, CartesianGrid, Line, LineChart, PolarAngleAxis, PolarGrid, PolarRadiusAxis, Radar, RadarChart, ResponsiveContainer, Scatter, ScatterChart, Tooltip, XAxis, YAxis } from "recharts";
import { api, download } from "./api";
import { useAuth } from "./auth";
import { Resource } from "./Resource";
import { Header, Notice, State, show, useFetch, useRun, type Page } from "./ui";

const Box = ({ title, children }: { title: string; children: React.ReactElement }) => (
  <section className="card"><h2 className="mb-2 font-extrabold">{title}</h2><div className="h-64"><ResponsiveContainer>{children}</ResponsiveContainer></div></section>
);

function StudentProgress({ id }: { id: string }) {
  const { user } = useAuth();
  const [from, setFrom] = useState("");
  const [to, setTo] = useState("");
  const [version, setVersion] = useState(0);
  const query = new URLSearchParams({ ...(from && { from }), ...(to && { to }) });
  const { data, error, loading } = useFetch<any>(`/analytics/student/${id}/?${query}`);
  const { run, busy, message } = useRun(() => setVersion((v) => v + 1));
  const [estimates, setEstimates] = useState<any>();
  const can = user!.permissions.includes("reports.publish");
  const teacher = user!.permissions.some((p) => p.startsWith("academics."));
  return (
    <>
      <div className="mb-3 flex flex-wrap items-end gap-2">
        <label className="text-sm font-semibold">From<input type="date" className="field" value={from} onChange={(e) => setFrom(e.target.value)} /></label>
        <label className="text-sm font-semibold">To<input type="date" className="field" value={to} onChange={(e) => setTo(e.target.value)} /></label>
        <button className="chip" onClick={() => run(() => download(`/analytics/student/${id}/report.pdf?${query}`, "progress-report.pdf"), "Downloaded.")}>PDF report</button>
        {can && <button className="chip" disabled={busy} onClick={() => run(() => api(`/analytics/student/${id}/generate-report/`, {}, "POST"), "Draft created below. Review it, then publish.")}>Draft summary</button>}
        {can && <button className="chip" disabled={busy} onClick={() => run(() => api(`/analytics/student/${id}/generate-report/`, { use_ai: true }), "AI draft created. Check it before publishing.")}>Draft with AI</button>}
        {teacher && <button className="chip" onClick={() => run(async () => setEstimates(await api(`/ml/student/${id}/predictions/`)), "")}>Estimates</button>}
      </div>
      {message}
      <State loading={loading} error={error} />
      {data && (
        <div className="space-y-4">
          <section className="grid grid-cols-2 gap-3 lg:grid-cols-4">
            {([["Average score %", data.overall_percent, "bg-navy text-white"], ["Attendance %", data.attendance_percent, "bg-blue text-white"], ["Homework %", data.homework_percent, "bg-orange"], ["Category", data.category, "bg-sun"]] as const).map(([label, v, tone]) => (
              <div key={label} className={`rounded-3xl p-4 ${tone}`}><p className="text-xl font-extrabold">{show(v)}</p><p className="text-sm font-semibold">{label}</p></div>
            ))}
          </section>
          <p className="text-xs text-navy/60">{data.criteria}</p>
          {data.skills.length > 0 && (
            <div className="grid gap-4 lg:grid-cols-2">
              <Box title="Skills (average %)">
                <RadarChart data={data.skills}><PolarGrid /><PolarAngleAxis dataKey="skill" /><PolarRadiusAxis domain={[0, 100]} />
                  <Radar name="Average" dataKey="average" stroke="#1f5aa6" fill="#1f5aa6" fillOpacity={0.25} />
                  <Radar name="Latest" dataKey="latest" stroke="#f7941d" fill="#f7941d" fillOpacity={0.15} /><Tooltip /></RadarChart>
              </Box>
              <Box title="Monthly average %">
                <LineChart data={data.monthly}><CartesianGrid vertical={false} /><XAxis dataKey="month" /><YAxis domain={[0, 100]} width={32} /><Tooltip />
                  <Line dataKey="average" name="Average %" stroke="#6f2c91" strokeWidth={3} /></LineChart>
              </Box>
            </div>
          )}
          <section className="card">
            <p><b>Strengths:</b> {show(data.strengths)}</p>
            <p><b>Needs practice:</b> {show(data.needs_practice)}</p>
            <p><b>Trend:</b> {show(data.trend)} · <b>Consistency:</b> {show(data.consistency)}</p>
            {data.recommendations.map((r: string) => <p key={r} className="mt-1">• {r}</p>)}
          </section>
        </div>
      )}
      {estimates && (
        <section className="card mt-4">
          <h2 className="font-extrabold">Estimated next scores (model output, not marks)</h2>
          {estimates.available ? estimates.estimates.map((e: any) => <p key={e.skill}>{e.skill}: about {e.estimated_next_percent}% (typical error ±{estimates.typical_error_points})</p>) : <p>{estimates.reason ?? "Not enough history for this student."}</p>}
        </section>
      )}
      <div className="mt-4">
        <h2 className="mb-2 text-lg font-extrabold">Reviewed summaries</h2>
        <Resource key={version} header={false} canWrite={can} config={{
          title: "Summaries", endpoint: `/reports/`, noCreate: true,
          columns: [["created_at", "Date"], ["student_label", "Student"], ["text", "Summary"], ["published_at", "Published"]],
          fields: [{ name: "text", label: "Summary", type: "textarea", required: true }],
          actions: can ? [{ label: "Publish", show: (r) => !r.published_at, post: (r) => [`/reports/${r.id}/publish/`] }] : [],
        }} />
      </div>
    </>
  );
}

export function Progress() {
  const { data, error, loading } = useFetch<Page>("/students/?page_size=500");
  const [id, setId] = useState("");
  const chosen = id || data?.results[0]?.id;
  return (
    <>
      <Header title="Progress" />
      <State loading={loading} error={error} />
      {data && data.count === 0 && <Notice>No student records are linked to you yet.</Notice>}
      {data && data.count > 1 && (
        <select aria-label="Student" className="field mb-3 max-w-md" value={chosen} onChange={(e) => setId(e.target.value)}>
          {data.results.map((s) => <option key={s.id} value={s.id}>{s.student_code} {s.full_name}</option>)}
        </select>
      )}
      {chosen && <StudentProgress key={chosen} id={chosen} />}
    </>
  );
}

export function Analytics() {
  const { user } = useAuth();
  const { data, error, loading } = useFetch<any>("/analytics/overview/");
  const { run, busy, message } = useRun();
  const [outcome, setOutcome] = useState("");
  return (
    <>
      <Header title="Analytics" />
      <State loading={loading} error={error} />
      {data && (
        <div className="space-y-4">
          <div className="grid gap-4 lg:grid-cols-2">
            {(["skills", "batches"] as const).map((k) => (
              <Box key={k} title={k === "skills" ? "Average % by skill" : "Average % by batch"}>
                <BarChart data={data[k]}><CartesianGrid vertical={false} /><XAxis dataKey="name" /><YAxis domain={[0, 100]} width={32} /><Tooltip />
                  <Bar dataKey="average" name="Average %" fill="#1f5aa6" radius={[8, 8, 0, 0]} maxBarSize={48} /></BarChart>
              </Box>
            ))}
          </div>
          <Box title="Attendance and score (one dot per student)">
            <ScatterChart><CartesianGrid /><XAxis type="number" dataKey="attendance" name="Attendance %" domain={[0, 100]} /><YAxis type="number" dataKey="score" name="Score %" domain={[0, 100]} width={32} /><Tooltip />
              <Scatter data={data.attendance_vs_score} fill="#6f2c91" /></ScatterChart>
          </Box>
          <p className="text-xs text-navy/60">{data.note}</p>
          <section className="card">
            <h2 className="font-extrabold">Students who may need more support</h2>
            {data.needs_support.length === 0 ? <p>None flagged.</p> : data.needs_support.map((s: any) => <p key={s.id}>{s.code} {s.name}: {s.average}%</p>)}
          </section>
          {user!.permissions.includes("academics.manage") && (
            <section className="card">
              <button className="btn" disabled={busy} onClick={() => run(async () => {
                const r = await api<any>("/ml/train/", {}, "POST");
                setOutcome(r.trained ? `Model trained: ${r.algorithm}, using ${r.rows} rows.` : r.reason);
              }, "")}>Train prediction model</button>
              {outcome && <p className="mt-2">{outcome}</p>}
              {message}
            </section>
          )}
        </div>
      )}
    </>
  );
}
