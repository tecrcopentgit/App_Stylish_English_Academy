# API (v1)

Live reference: /api/docs/ (OpenAPI at /api/schema/). Auth header: `Authorization: Bearer <access>`.
Lists are paginated: {count, next, previous, results}. Errors: {"error": {"status", "detail"}}.

## Implemented

| Method and path | Who |
|---|---|
| GET /api/health/ | public |
| POST /api/v1/auth/login/ {identifier, password} | public, 10/min |
| POST /api/v1/auth/refresh/ {refresh} | public, 30/min |
| POST /api/v1/auth/logout/ {refresh} | signed in |
| GET /api/v1/auth/me/ | signed in |
| POST /api/v1/auth/forgot-password/ {email} | public |
| POST /api/v1/auth/reset-password/ {uid, token, password} | public |
| GET /api/v1/students/ , /{id}/ | scoped to what the user may see |
| POST /api/v1/students/ , PATCH/PUT /{id}/ | students.manage |
| GET /api/v1/staff/ , /{id}/ | staff.view |
| GET /api/v1/admin/dashboard/ | dashboard.view |

## Planned

/attendance/, /performance/, /analytics/student/{id}/..., /ml/student/{id}/..., /courses/,
/enrolments/, /fees/, /payments/create-order/, /payments/webhook/, /ai/chat/, /whatsapp/...


## Added: staff, salary, performance, automation

- `POST /staff/<id>/photo/` and `POST /students/<id>/photo/` (multipart field `photo`, JPEG or PNG, up to 2 MB).
- `GET /analytics/staff/<id>/` and `GET /analytics/staff-overview/`: need `staff.manage` or `academics.manage`; staff can read their own. Salary history needs `salary.view` or `salary.manage`.
- `POST /salaries/generate/` body `{"month": "2026-12-01"}`: creates records from each active person's `monthly_salary`. Needs `salary.manage`. Existing records are kept.
- `monthly_salary` on staff is only visible to, and changeable by, people with `salary.view` or `salary.manage`.
- Daily job: `python manage.py run_automations`. Schedule it with cron, a host scheduler or Celery beat.
- Photos are stored under `backend/media/` in development. In production use object storage, not the app server's disk.
