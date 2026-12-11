import ForceChange from "./ForceChange";
import { useEffect, useState, type ReactNode } from "react";
import { NavLink, Navigate, Route, Routes, useLocation } from "react-router-dom";
import { useAuth } from "./auth";
import { BRAND } from "./brand";
import Dashboard from "./Dashboard";
import { Account, Assistant, Fees, Finance, Inbox, Learn, Tools } from "./Family";
import { ForgotPassword, Login, Register, ResetPassword } from "./Login";
import { MODULES } from "./modules";
import { Students } from "./People";
import { Analytics, Progress } from "./Progress";
import { Resource } from "./Resource";
import { Assessments, Classes } from "./Teaching";
import { Notice } from "./ui";

interface PageDef { to: string; label: string; group: string; element: ReactNode; }

export default function App() {
  const { user, ready, logout } = useAuth();
  const [menu, setMenu] = useState(false);
  const { pathname } = useLocation();
  useEffect(() => setMenu(false), [pathname]);

  if (!ready) return <main className="p-8"><Notice>Loading…</Notice></main>;
  if (!user)
    return (
      <Routes>
        <Route path="/forgot-password" element={<ForgotPassword />} />
        <Route path="/reset-password" element={<ResetPassword />} />
        <Route path="/register" element={<Register />} />
        <Route path="*" element={<Login />} />
      </Routes>
    );

  if (user.must_change_password) return <ForceChange />;

  // Hiding links is only for convenience; the API enforces every permission.
  const family = user.role === "student" || user.role === "parent";
  const has = (...codes: string[]) => codes.some((c) =>
    c === "@all" || (c === "@staff" ? !family : user.permissions.includes(c)));
  const pages: PageDef[] = [];
  const add = (when: boolean, to: string, label: string, group: string, element: ReactNode) => {
    if (when) pages.push({ to, label, group, element });
  };
  add(has("dashboard.view"), "/dashboard", "Home", "Main", <Dashboard />);
  add(family, "/progress", "Progress", "Main", <Progress />);
  add(family, "/learn", "Courses", "Main", <Learn />);
  add(family, "/fees", "Fees", "Main", <Fees />);
  add(has("students.view_all", "students.view_basic", "students.view_assigned"), "/students", "Students", "Main", <Students />);
  add(has("academics.record"), "/classes", "Classes", "Teaching", <Classes />);
  add(has("academics.record"), "/assessments", "Assessments", "Teaching", <Assessments />);
  add(has("academics.record", "academics.manage"), "/progress", "Progress", "Teaching", <Progress />);
  add(has("academics.record", "academics.manage"), "/analytics", "Analytics", "Teaching", <Analytics />);
  add(!family, "/learn", "Course player", "Teaching", <Learn />);
  add(has("finance.view"), "/finance", "Finance summary", "Finance", <Finance />);
  for (const m of MODULES) {
    const hidden = family && ["modules", "batches", "courses"].includes(m.key);
    add(!hidden && has(...m.see), `/${m.key}`, m.title, m.group, <Resource key={m.key} config={m} canWrite={has(...m.write)} />);
  }
  add(true, "/notifications", "Notifications", "Me", <Inbox />);
  add(true, "/assistant", "Assistant", "Me", <Assistant />);
  add(has("students.manage", "staff.manage", "parents.manage", "notifications.send"), "/tools", "Account tools", "Me", <Tools />);
  add(true, "/account", "My account", "Me", <Account />);

  const groups = [...new Set(pages.map((p) => p.group))];
  const tabs = pages.slice(0, 3);
  return (
    <div className="mx-auto flex max-w-7xl flex-col gap-4 p-3 pb-24 md:flex-row md:gap-6 md:p-4">
      <aside className={`card shrink-0 flex-col md:sticky md:top-4 md:flex md:h-[calc(100vh-2rem)] md:w-60 md:overflow-y-auto ${menu ? "flex" : "hidden"}`}>
        <div className="mb-3 flex items-center gap-3">
          <img src="/mark.png" alt="" className="h-14" />
          <span className="font-extrabold leading-tight">{BRAND}</span>
        </div>
        <nav>
          {groups.map((g) => (
            <div key={g} className="mb-3">
              <p className="mb-1 text-xs font-bold uppercase text-navy/50">{g}</p>
              {pages.filter((p) => p.group === g).map((p) => (
                <NavLink key={p.to} to={p.to} className={({ isActive }) => `mb-1 block rounded-full px-4 py-1.5 text-sm font-semibold ${isActive ? "bg-navy text-white" : "hover:bg-navy/5"}`}>{p.label}</NavLink>
              ))}
            </div>
          ))}
        </nav>
        <p className="mt-auto text-sm font-bold">{user.full_name}</p>
        <p className="mb-2 text-sm text-navy/60">{user.role_name}</p>
        <button className="chip" onClick={logout}>Sign out</button>
      </aside>
      <main className={`min-w-0 flex-1 ${menu ? "hidden md:block" : ""}`}>
        <Routes>
          {pages.map((p) => <Route key={p.to} path={p.to} element={p.element} />)}
          <Route path="*" element={<Navigate to={pages[0].to} replace />} />
        </Routes>
      </main>
      <nav aria-label="Quick links" className="fixed inset-x-0 bottom-0 flex justify-around bg-white p-3 shadow-[0_-2px_12px_#0001] md:hidden">
        {tabs.map((p) => <NavLink key={p.to} to={p.to} onClick={() => setMenu(false)} className={({ isActive }) => `chip ${isActive && !menu ? "chip-on" : ""}`}>{p.label}</NavLink>)}
        <button className={`chip ${menu ? "chip-on" : ""}`} onClick={() => setMenu(!menu)}>Menu</button>
      </nav>
    </div>
  );
}
