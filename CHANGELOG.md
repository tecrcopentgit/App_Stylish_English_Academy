# Changelog

## Unreleased: role-based mobile apps
- Staff: phone, email, age, department, photo and monthly salary on the staff record; photo upload for staff and students.
- Students: class (standard), school, email, photo; guardian name, relation and phone shown to trainers.
- Staff performance: `/analytics/staff/<id>/` and `/analytics/staff-overview/` (simple average of evaluations, attendance, tasks and student results, with trend).
- Salaries: `POST /salaries/generate/` prepares a month from each person's monthly salary.
- Automation: `python manage.py run_automations` (fee reminders, low attendance and needs-support alerts; run daily).
- Mobile: separate admin, staff, student and parent experiences, charts, course pages, quizzes, video upload, AI chat.

## 0.2.0
- All backend modules, role-based web app, CI and mobile release workflows, guide.

## 0.1.0 - 2026-12-08
- Phase 1 foundation: Django API with auth, roles and scoped student access; React admin portal
  (login, password reset, dashboard, students, staff); Flutter source; design documents.
