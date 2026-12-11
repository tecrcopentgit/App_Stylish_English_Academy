import { Bar, BarChart, CartesianGrid, ResponsiveContainer, Tooltip, XAxis, YAxis } from "recharts";
import { useAuth } from "./auth";
import { Header, Notice, useFetch } from "./ui";

interface Stats {
  total_students: number; active_students: number; new_admissions: number; total_staff: number;
  active_trainers: number; total_courses: number; active_batches: number; online_enrolments: number;
  offline_enrolments: number; hybrid_enrolments: number;
  monthly_revenue?: string; monthly_expenses?: string; outstanding_fees?: string; monthly_salary?: string;
  attendance_today: string; average_score: number | null;
  admission_trend: { month: string; admissions: number }[];
}

const TILES: [keyof Omit<Stats, "admission_trend">, string, string][] = [
  ["total_students", "Total students", "bg-navy text-white"],
  ["active_students", "Active students", "bg-blue text-white"],
  ["new_admissions", "New admissions this month", "bg-orange"],
  ["total_staff", "Total staff", "bg-sun"],
  ["active_trainers", "Active trainers", "bg-plum text-white"],
  ["total_courses", "Courses", "bg-white"],
  ["active_batches", "Active batches", "bg-white"],
  ["online_enrolments", "Online enrolments", "bg-white"],
  ["offline_enrolments", "Offline enrolments", "bg-white"],
  ["hybrid_enrolments", "Hybrid enrolments", "bg-white"],
];

export default function Dashboard() {
  const { user } = useAuth();
  const { data, error, loading } = useFetch<Stats>("/admin/dashboard/");
  return (
    <>
      <Header title="Home" subtitle={`Welcome, ${user?.full_name}`} />
      {loading && <Notice>Loading…</Notice>}
      {error && <Notice error>{error}</Notice>}
      {data && (
        <>
          <section className="grid grid-cols-2 gap-4 lg:grid-cols-5">
            {TILES.map(([key, label, tone]) => (
              <div key={key} className={`rounded-3xl p-5 shadow-sm ${tone}`}>
                <p className="text-3xl font-extrabold">{data[key]}</p>
                <p className="mt-1 text-sm font-semibold">{label}</p>
              </div>
            ))}
          </section>
          <section className="mt-4 grid grid-cols-2 gap-4 lg:grid-cols-3">
            {([["Attendance today", data.attendance_today], ["Average score %", data.average_score], ["Fees and income this month", data.monthly_revenue], ["Expenses this month", data.monthly_expenses], ["Outstanding fees", data.outstanding_fees], ["Salaries this month", data.monthly_salary]] as const)
              .filter(([, v]) => v !== undefined).map(([label, v]) => (
                <div key={label} className="card"><p className="text-2xl font-extrabold">{v ?? "—"}</p><p className="text-sm font-semibold">{label}</p></div>
              ))}
          </section>
          <section className="card mt-6">
            <h2 className="mb-4 text-lg font-extrabold">Admissions, last 6 months</h2>
            <div className="h-72">
              <ResponsiveContainer>
                <BarChart data={data.admission_trend}>
                  <CartesianGrid vertical={false} stroke="#e8e4dc" />
                  <XAxis dataKey="month" tickLine={false} />
                  <YAxis allowDecimals={false} tickLine={false} axisLine={false} width={32} />
                  <Tooltip />
                  <Bar dataKey="admissions" name="Admissions" fill="#1f5aa6" radius={[8, 8, 0, 0]} maxBarSize={56} />
                </BarChart>
              </ResponsiveContainer>
            </div>
          </section>
        </>
      )}
    </>
  );
}
