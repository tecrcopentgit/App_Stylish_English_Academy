import type { Config, Field } from "./Resource";
import type { Row } from "./ui";

const student: Field = { name: "student", label: "Student", type: "ref", required: true, ref: { endpoint: "/students/", label: (r) => `${r.student_code} ${r.full_name}` } };
const staff: Field = { name: "staff", label: "Staff member", type: "ref", required: true, ref: { endpoint: "/staff/", label: (r) => `${r.staff_code} ${r.full_name}` } };
const course: Field = { name: "course", label: "Course", type: "ref", required: true, ref: { endpoint: "/courses/", label: (r) => r.title } };
const batch: Field = { name: "batch", label: "Batch", type: "ref", required: true, ref: { endpoint: "/batches/", label: (r) => `${r.course_label} / ${r.name}` } };
const t = (name: string, label: string, required = true): Field => ({ name, label, required });
const d = (name: string, label: string, required = true): Field => ({ name, label, required, type: "date" });
const n = (name: string, label: string, required = true): Field => ({ name, label, required, type: "number" });
const area = (name: string, label: string, required = false): Field => ({ name, label, required, type: "textarea" });
const sel = (name: string, label: string, options: Field["options"], required = true): Field => ({ name, label, required, type: "select", options });
const check = (name: string, label: string): Field => ({ name, label, type: "checkbox" });
const account: Field[] = [
  t("full_name", "Full name"), { name: "email", label: "Email", type: "email" }, t("phone", "Phone", false),
  { name: "password", label: "Temporary password", type: "password", required: true },
];
const DAYS = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"];
const pdf = (label: string, url: (r: Row) => string, name: string, when?: (r: Row) => boolean) =>
  ({ label, show: when, file: (r: Row) => [url(r), name] as [string, string] });
const decide = (base: string) => [
  { label: "Approve", show: (r: Row) => r.state === "pending", post: (r: Row) => [`${base}${r.id}/decide/`, { approve: true }] as [string, unknown] },
  { label: "Reject", show: (r: Row) => r.state === "pending", post: (r: Row) => [`${base}${r.id}/decide/`, { approve: false }] as [string, unknown] },
];

export interface Module extends Config { key: string; group: string; see: string[]; write: string[]; }
const MANAGERS = ["staff.manage"];
const STAFF_ONLY = ["@staff"];
const ALL = ["@all"];

export const MODULES: Module[] = [
  { key: "enquiries", group: "Admissions", title: "Enquiries", endpoint: "/enquiries/", see: ["enquiries.manage"], write: ["enquiries.manage"], search: true,
    columns: [["name", "Name"], ["phone", "Phone"], ["interest", "Interested in"], ["follow_up_on", "Follow up"], ["status", "Status"]],
    fields: [t("name", "Name"), t("phone", "Phone"), t("interest", "Interested in", false), d("follow_up_on", "Follow up on", false), sel("status", "Status", ["new", "follow_up", "admitted", "closed"]), area("notes", "Notes")] },
  { key: "parents", group: "Admissions", title: "Parents", endpoint: "/parents/", see: ["parents.manage"], write: ["parents.manage"], search: true,
    columns: [["full_name", "Name"], ["phone", "Phone"], ["email", "Email"], ["whatsapp_number", "WhatsApp"], ["whatsapp_opt_in_at", "Opted in"]],
    fields: [...account.map((f) => ({ ...f, createOnly: true })), t("whatsapp_number", "WhatsApp number", false), check("whatsapp_opt_in", "Parent agreed to WhatsApp messages")] },
  { key: "access-requests", group: "Admissions", title: "Access requests", endpoint: "/access-requests/", hint: "Parents and students who registered and asked to be linked to a student ID. Check before approving.", see: ["parents.manage", "students.manage"], write: [],
    columns: [["user_label", "Account"], ["student_code", "Student ID"], ["relation", "Relation"], ["state", "State"]],
    actions: [{ label: "Approve", show: (r) => r.state === "pending", post: (r) => [`/access-requests/${r.id}/decide/`, { approve: true }] }, { label: "Reject", show: (r) => r.state === "pending", post: (r) => [`/access-requests/${r.id}/decide/`, { approve: false }] }] },
  { key: "guardians", group: "Admissions", title: "Parent-child links", endpoint: "/guardians/", hint: "Parents see a child only after the link is verified.", see: ["parents.manage"], write: ["parents.manage"], remove: true,
    columns: [["parent_label", "Parent"], ["student_label", "Child"], ["relation", "Relation"], ["verified_at", "Verified"]],
    fields: [{ name: "parent", label: "Parent", type: "ref", required: true, ref: { endpoint: "/parents/", label: (r) => `${r.full_name} ${r.phone ?? ""}` } }, student, sel("relation", "Relation", ["father", "mother", "guardian"]), check("verified", "I have verified this relationship")] },

  { key: "staff", group: "Staff", title: "Staff", endpoint: "/staff/", see: ["staff.view", "staff.manage"], write: MANAGERS, search: true,
    columns: [["staff_code", "ID"], ["full_name", "Name"], ["role_name", "Role"], ["designation", "Designation"], ["status", "Status"]],
    fields: [...account.map((f) => ({ ...f, createOnly: true })),
      { ...sel("role", "Role", undefined), type: "ref", createOnly: true, ref: { endpoint: "/roles/", value: "slug", label: (r) => r.name } },
      { ...t("staff_code", "Staff ID"), createOnly: true }, { ...d("joining_date", "Joining date"), createOnly: true },
      t("designation", "Designation", false), t("qualification", "Qualification", false), sel("status", "Status", ["active", "on_leave", "left"], false)] },
  { key: "my-attendance", group: "Staff", title: "Staff attendance", endpoint: "/staff-attendance/", see: STAFF_ONLY, write: [],
    columns: [["staff_label", "Staff"], ["date", "Date"], ["check_in", "In"], ["check_out", "Out"], ["is_late", "Late"]] },
  { key: "leave", group: "Staff", title: "Leave", endpoint: "/leave/", see: STAFF_ONLY, write: STAFF_ONLY, edit: false,
    columns: [["staff_label", "Staff"], ["start_date", "From"], ["end_date", "To"], ["reason", "Reason"], ["state", "State"]],
    fields: [d("start_date", "From"), d("end_date", "To"), t("reason", "Reason")], actions: decide("/leave/") },
  { key: "tasks", group: "Staff", title: "Tasks", endpoint: "/tasks/", see: STAFF_ONLY, write: MANAGERS,
    columns: [["staff_label", "Staff"], ["title", "Task"], ["due_date", "Due"], ["done", "Done"]],
    fields: [staff, t("title", "Task"), d("due_date", "Due", false)], actions: [{ label: "Mark done", show: (r) => !r.done, post: (r) => [`/tasks/${r.id}/complete/`] }] },
  { key: "evaluations", group: "Staff", title: "Evaluations", endpoint: "/evaluations/", see: STAFF_ONLY, write: MANAGERS,
    columns: [["staff_label", "Staff"], ["month", "Month"], ["score", "Score /10"], ["remarks", "Remarks"], ["approved_by_label", "Approved by"]],
    fields: [staff, d("month", "Month"), n("score", "Score 1 to 10"), area("remarks", "Remarks")], actions: [{ label: "Approve", show: (r) => !r.approved_by, post: (r) => [`/evaluations/${r.id}/approve/`] }] },
  { key: "salaries", group: "Staff", title: "Salaries", endpoint: "/salaries/", see: STAFF_ONLY, write: ["salary.manage"],
    columns: [["staff_label", "Staff"], ["month", "Month"], ["net", "Net Rs."], ["paid_on", "Paid on"]],
    fields: [staff, d("month", "Month"), n("basic", "Basic"), n("allowances", "Allowances", false), n("deductions", "Deductions", false), n("advance", "Advance recovery", false)],
    actions: [{ label: "Mark paid", show: (r) => !r.paid_on, post: (r) => [`/salaries/${r.id}/pay/`] }, pdf("Slip", (r) => `/salaries/${r.id}/slip/`, "salary-slip.pdf")] },
  { key: "roles", group: "Staff", title: "Roles and permissions", endpoint: "/roles/", see: ["roles.manage"], write: ["roles.manage"],
    columns: [["name", "Role"], ["permissions", "Permissions"]],
    fields: [t("slug", "Short code"), t("name", "Name"), { name: "permissions", label: "Permissions (Ctrl/Cmd for several)", type: "multi", options: [] }] },

  { key: "courses", group: "Academics", title: "Courses", endpoint: "/courses/", see: ALL, write: ["courses.manage"], search: true,
    columns: [["title", "Course"], ["mode", "Mode"], ["level", "Level"], ["price", "Fee Rs."], ["is_published", "Published"]],
    fields: [t("title", "Title"), t("slug", "Web name (letters-and-dashes)"), sel("mode", "Mode", ["offline", "online", "hybrid"]), sel("level", "Level", ["beginner", "intermediate", "advanced"], false), n("duration_weeks", "Weeks", false), n("price", "Fee Rs."), area("description", "Description"), area("objectives", "Learning objectives"), t("thumbnail_url", "Thumbnail link", false), check("is_published", "Published")] },
  { key: "batches", group: "Academics", title: "Batches", endpoint: "/batches/", see: ALL, write: ["batches.manage"],
    columns: [["course_label", "Course"], ["name", "Batch"], ["start_date", "Starts"], ["is_active", "Active"]],
    fields: [course, t("name", "Name"), d("start_date", "Starts"), d("end_date", "Ends", false), check("is_active", "Active")] },
  { key: "trainers", group: "Academics", title: "Trainer assignments", endpoint: "/assignments-staff/", see: ["batches.manage"], write: ["batches.manage"],
    columns: [["staff_label", "Trainer"], ["batch_label", "Batch"], ["ended_on", "Ended"]], fields: [staff, batch, d("ended_on", "Ended on", false)] },
  { key: "enrolments", group: "Academics", title: "Enrolments", endpoint: "/enrolments/", see: ["enrolments.manage", "students.manage", "batches.manage"], write: ["enrolments.manage", "students.manage", "batches.manage"],
    columns: [["student_label", "Student"], ["course_label", "Course"], ["batch_label", "Batch"], ["status", "Status"]],
    fields: [student, course, { ...batch, required: false }, d("enrolled_on", "Enrolled on"), sel("status", "Status", ["active", "completed", "withdrawn"])] },
  { key: "timetable", group: "Academics", title: "Timetable", endpoint: "/timetable/", see: ALL, write: ["batches.manage"], remove: true,
    columns: [["batch_label", "Batch"], ["weekday", "Day", (v) => DAYS[v]], ["starts_at", "From"], ["ends_at", "To"], ["room", "Room"]],
    fields: [batch, sel("weekday", "Day", DAYS.map((x, i) => [String(i), x])), { name: "starts_at", label: "From", type: "time", required: true }, { name: "ends_at", label: "To", type: "time", required: true }, t("room", "Room", false)] },
  { key: "attendance", group: "Academics", title: "Attendance", endpoint: "/attendance/", see: ALL, write: [],
    columns: [["student_label", "Student"], ["session_label", "Class"], ["status", "Status"]] },
  { key: "corrections", group: "Academics", title: "Attendance corrections", endpoint: "/corrections/", see: ["academics.record", "attendance.manage"], write: ["academics.record", "attendance.manage"], edit: false,
    columns: [["attendance_label", "Record"], ["requested_status", "Change to"], ["reason", "Reason"], ["state", "State"]],
    fields: [{ name: "attendance", label: "Attendance record", type: "ref", required: true, ref: { endpoint: "/attendance/", label: (r) => `${r.student_label} ${r.session_label} (${r.status})` } }, sel("requested_status", "Correct status", ["present", "absent", "late", "leave"]), t("reason", "Reason")],
    actions: decide("/corrections/").map((a) => ({ ...a })) },
  { key: "results", group: "Academics", title: "Results", endpoint: "/results/", see: ALL, write: [],
    columns: [["student_label", "Student"], ["assessment_label", "Assessment"], ["marks", "Marks"], ["remarks", "Remarks"]] },

  { key: "modules", group: "Online learning", title: "Course modules", endpoint: "/modules/", see: ["lms.manage"], write: ["lms.manage"], remove: true,
    columns: [["course_label", "Course"], ["position", "Order"], ["title", "Module"]], fields: [course, t("title", "Title"), n("position", "Order")] },
  { key: "lessons", group: "Online learning", title: "Lessons", endpoint: "/lessons/", see: ["lms.manage"], write: ["lms.manage"], remove: true,
    columns: [["module_label", "Module"], ["position", "Order"], ["title", "Lesson"], ["video_uid", "Video ID"]],
    fields: [{ name: "module", label: "Module", type: "ref", required: true, ref: { endpoint: "/modules/", label: (r) => `${r.course_label} / ${r.title}` } }, t("title", "Title"), n("position", "Order"), area("content", "Lesson text"), t("video_uid", "Cloudflare video ID", false), t("resource_url", "PDF link", false)] },
  { key: "quizzes", group: "Online learning", title: "Quizzes", endpoint: "/quizzes/", see: ["lms.manage"], write: ["lms.manage"],
    columns: [["course_label", "Course"], ["title", "Quiz"], ["time_limit_minutes", "Minutes"], ["pass_percent", "Pass %"]],
    fields: [course, t("title", "Title"), n("time_limit_minutes", "Minutes"), n("pass_percent", "Pass %"), n("max_attempts", "Attempts allowed")] },
  { key: "questions", group: "Online learning", title: "Quiz questions", endpoint: "/questions/", see: ["lms.manage"], write: ["lms.manage"], remove: true,
    columns: [["quiz_label", "Quiz"], ["text", "Question"], ["answer", "Answer"]],
    fields: [{ name: "quiz", label: "Quiz", type: "ref", required: true, ref: { endpoint: "/quizzes/", label: (r) => r.title } }, sel("kind", "Type", [["mcq", "Multiple choice"], ["true_false", "True or false"], ["short", "Short answer"]]), area("text", "Question", true), { name: "options", label: "Choices (multiple choice only)", type: "list" }, t("answer", "Correct answer"), n("marks", "Marks")] },
  { key: "coursework", group: "Online learning", title: "Assignments", endpoint: "/coursework/", see: ["lms.manage"], write: ["lms.manage"],
    columns: [["course_label", "Course"], ["title", "Assignment"], ["due_date", "Due"]], fields: [course, t("title", "Title"), area("instructions", "Instructions", true), d("due_date", "Due", false)] },
  { key: "submissions", group: "Online learning", title: "Submitted work", endpoint: "/submissions/", see: ["lms.manage", "academics.record"], write: ["lms.manage", "academics.record"],
    columns: [["student_label", "Student"], ["assignment_label", "Assignment"], ["answer", "Answer"], ["marks", "Marks"], ["feedback", "Feedback"]], fields: undefined },
  { key: "certificates", group: "Online learning", title: "Certificates", endpoint: "/certificates/", see: ALL, write: [],
    columns: [["student_label", "Student"], ["course_label", "Course"], ["code", "Certificate ID"]], actions: [pdf("Download", (r) => `/certificates/${r.id}/download/`, "certificate.pdf")] },

  { key: "invoices", group: "Finance", title: "Fee invoices", endpoint: "/invoices/", see: ["finance.view"], write: ["finance.manage"], search: true,
    columns: [["student_label", "Student"], ["title", "Fee"], ["amount", "Rs."], ["discount", "Discount"], ["balance", "Due"], ["due_date", "Due date"]],
    fields: [student, { ...course, required: false }, sel("kind", "Type", ["course", "admission", "registration", "other"]), t("title", "Title"), n("amount", "Amount"), n("discount", "Discount or scholarship", false), t("discount_reason", "Discount reason", false), d("due_date", "Due date"), check("cancelled", "Cancelled")] },
  { key: "payments", group: "Finance", title: "Payments", endpoint: "/payments/", see: ["finance.view"], write: ["finance.manage"], edit: false,
    columns: [["invoice_label", "Invoice"], ["amount", "Rs."], ["method", "Method"], ["status", "Status"], ["paid_at", "Paid"], ["reference", "Reference"]],
    fields: [{ name: "invoice", label: "Invoice", type: "ref", required: true, ref: { endpoint: "/invoices/", label: (r) => `${r.student_label}: ${r.title} (due Rs.${r.balance})` } }, n("amount", "Amount received"), sel("method", "Method", ["cash", "upi", "card", "bank_transfer"]), t("reference", "Reference", false)],
    actions: [pdf("Receipt", (r) => `/payments/${r.id}/receipt/`, "receipt.pdf", (r) => r.status === "paid")] },
  { key: "refunds", group: "Finance", title: "Refunds", endpoint: "/refunds/", see: ["finance.view"], write: ["finance.manage"], edit: false,
    columns: [["payment_label", "Payment"], ["amount", "Rs."], ["reason", "Reason"]],
    fields: [{ name: "payment", label: "Payment", type: "ref", required: true, ref: { endpoint: "/payments/", label: (r) => `${r.invoice_label} Rs.${r.amount} (${r.status})` } }, n("amount", "Amount"), t("reason", "Reason")] },
  { key: "expenses", group: "Finance", title: "Expenses", endpoint: "/expenses/", see: ["finance.view"], write: ["finance.manage"],
    columns: [["date", "Date"], ["category", "Category"], ["amount", "Rs."], ["note", "Note"]],
    fields: [sel("category", "Category", ["salary", "rent", "electricity", "internet", "learning_materials", "marketing", "maintenance", "other"]), n("amount", "Amount"), d("date", "Date"), t("note", "Note", false)] },
  { key: "income", group: "Finance", title: "Other income", endpoint: "/income/", see: ["finance.view"], write: ["finance.manage"],
    columns: [["date", "Date"], ["amount", "Rs."], ["note", "Source"]], fields: [n("amount", "Amount"), d("date", "Date"), t("note", "Source")] },

  { key: "announcements", group: "Communication", title: "Announcements", endpoint: "/announcements/", see: ALL, write: ["notifications.send"], edit: false,
    columns: [["created_at", "Date"], ["title", "Title"], ["body", "Message"], ["audience", "For"]],
    fields: [t("title", "Title"), area("body", "Message", true), sel("audience", "Send to", ["everyone", "students", "parents", "staff"])] },
  { key: "whatsapp", group: "Communication", title: "WhatsApp log", endpoint: "/whatsapp/", see: ["notifications.send"], write: [],
    columns: [["student_label", "Student"], ["to", "Number"], ["template", "Template"], ["status", "Status"], ["error", "Error"]],
    actions: [{ label: "Retry", show: (r) => r.status === "failed", post: (r) => [`/whatsapp/${r.id}/retry/`] }] },
  { key: "audit", group: "Communication", title: "Audit log", endpoint: "/audit-log/", see: ["audit.view"], write: [],
    columns: [["created_at", "When"], ["actor_label", "Who"], ["action", "Action"], ["object_type", "Record type"]] },
];

export const PERMISSION_CODES = ["dashboard.view", "students.view_all", "students.view_basic", "students.view_assigned", "students.manage", "parents.manage", "enquiries.manage", "staff.view", "staff.manage", "roles.manage", "courses.manage", "batches.manage", "enrolments.manage", "attendance.manage", "academics.record", "academics.manage", "reports.publish", "lms.manage", "finance.view", "finance.manage", "salary.view", "salary.manage", "notifications.send", "audit.view"];
MODULES.find((m) => m.key === "roles")!.fields![2].options = PERMISSION_CODES;
// Marking submitted work edits only marks and feedback.
Object.assign(MODULES.find((m) => m.key === "submissions")!, { fields: [n("marks", "Marks", false), t("feedback", "Feedback", false)], noCreate: true });
