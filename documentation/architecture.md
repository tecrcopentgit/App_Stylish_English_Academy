# Architecture

```mermaid
flowchart TD
  M[Flutter app<br/>admin, staff, student, parent] -->|HTTPS + JWT| API
  W[React admin portal] -->|HTTPS + JWT| API
  API[Django REST Framework<br/>auth, permissions, business rules] --> DB[(PostgreSQL)]
  API --> R[(Redis<br/>cache, queue)]
  R --> C[Celery workers]
  C --> ML[ml_engine<br/>pandas, scikit-learn]
  ML --> DB
  C --> X[Gemini, WhatsApp Cloud API, FCM]
  API --> P[Razorpay, Cloudflare Stream, S3]
  P -->|signed webhooks| API
```

In Phase 1 only the clients, API, database and optional Redis cache exist. Celery is configured
but has no tasks or worker service yet.

## Modules

| Django app | Holds | Phase |
|---|---|---|
| core | base model, branch, audit log | 1 |
| accounts | users, roles, permissions, auth | 1 |
| people | staff, students, parents, guardians | 1-2 |
| academics | courses, batches, assignments, enrolments | 1, 3 |
| attendance, performance, analytics | academic records | 4-5 |
| finance | fees, payments, salary, expenses | 6 |
| lms | lessons, quizzes, certificates | 7 |
| messaging, assistant | notifications, WhatsApp, AI | 8-9 |

Rule: ml_engine receives data frames and returns results; it never makes permission decisions.

## Roadmap

| Phase | Scope | Done when |
|---|---|---|
| 1 | Foundation, auth, ER design | backend tests and portal build pass; Flutter compiles |
| 2 | Staff, student, parent management; roles UI; file uploads; consent records | admin never needs django-admin |
| 3 | Courses, batches, timetable | trainer assigned from the portal |
| 4 | Attendance, assessments, daily activities | scenarios 5-7 pass |
| 5 | Analytics, charts, ML, reports | classification rules approved by head teacher |
| 6 | Fees, Razorpay, salary, expenses | webhook tests pass in Razorpay test mode |
| 7 | LMS, video, quizzes, certificates | scenarios 13-15 pass |
| 8 | Notifications, WhatsApp | approved templates delivered |
| 9 | AI assistants | permission tests on retrieval pass |
| 10 | Hardening, end-to-end tests, deployment | restore from backup proven |

Apply early for the Meta WhatsApp Business account, template approval and Razorpay KYC; these
depend on outside review.

Prediction models (Phase 5) need months of real assessment history. Until then the system should
show measured trends and rule-based categories only.
