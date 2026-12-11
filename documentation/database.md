# Database design

## Implemented (Phase 1)

```mermaid
erDiagram
  ROLE ||--o{ USER : has
  ROLE }o--o{ PERMISSION : grants
  USER ||--o{ LOGIN_HISTORY : records
  USER ||--o| STAFF_PROFILE : is
  USER |o--o| STUDENT_PROFILE : is
  USER ||--o| PARENT_PROFILE : is
  USER ||--o{ AUDIT_LOG : performs
  BRANCH |o--o{ STAFF_PROFILE : employs
  BRANCH |o--o{ STUDENT_PROFILE : admits
  BRANCH |o--o{ BATCH : hosts
  DEPARTMENT |o--o{ STAFF_PROFILE : groups
  STUDENT_PROFILE ||--o{ STUDENT_GUARDIAN : has
  PARENT_PROFILE ||--o{ STUDENT_GUARDIAN : has
  COURSE ||--o{ BATCH : runs
  COURSE ||--o{ ENROLMENT : receives
  BATCH |o--o{ ENROLMENT : seats
  STUDENT_PROFILE ||--o{ ENROLMENT : makes
  STAFF_PROFILE ||--o{ STAFF_ASSIGNMENT : holds
  BATCH ||--o{ STAFF_ASSIGNMENT : taught_by
```

## Planned (design only, no migrations yet)

```mermaid
erDiagram
  BATCH ||--o{ CLASS_SESSION : schedules
  CLASS_SESSION ||--o{ ATTENDANCE : records
  CLASS_SESSION ||--o{ DAILY_ACTIVITY : logs
  STUDENT_PROFILE ||--o{ ATTENDANCE : has
  STUDENT_PROFILE ||--o{ DAILY_ACTIVITY : has
  BATCH ||--o{ ASSESSMENT : sets
  ASSESSMENT ||--o{ ASSESSMENT_RESULT : yields
  STUDENT_PROFILE ||--o{ ASSESSMENT_RESULT : earns
  ASSESSMENT_RESULT ||--o{ SKILL_ASSESSMENT : breaks_down
  STUDENT_PROFILE ||--o{ PERFORMANCE_RECORD : has
  STUDENT_PROFILE ||--o{ PROGRESS_SNAPSHOT : has
  STUDENT_PROFILE ||--o{ LEARNING_ACTIVITY : does
  STUDENT_PROFILE ||--o{ LEARNING_RECOMMENDATION : gets
  ML_MODEL_VERSION ||--o{ PREDICTION_RECORD : produces
  STUDENT_PROFILE ||--o{ PREDICTION_RECORD : about
  STUDENT_PROFILE ||--o{ AI_PROGRESS_REPORT : about
  COURSE ||--o{ COURSE_MODULE : contains
  COURSE_MODULE ||--o{ LESSON : contains
  LESSON ||--o{ LEARNING_RESOURCE : attaches
  LESSON ||--o{ LESSON_PROGRESS : tracks
  LESSON ||--o{ ASSIGNMENT : sets
  ASSIGNMENT ||--o{ ASSIGNMENT_SUBMISSION : receives
  LESSON ||--o{ QUIZ : has
  QUIZ ||--o{ QUESTION : contains
  QUIZ ||--o{ QUIZ_ATTEMPT : receives
  ENROLMENT ||--o| CERTIFICATE : earns
  COURSE ||--o{ FEE_STRUCTURE : priced_by
  ENROLMENT ||--o{ INVOICE : billed
  INVOICE ||--o{ PAYMENT : settled_by
  PAYMENT ||--o{ REFUND : reversed_by
  PAYMENT ||--o| INCOME : books
  STAFF_PROFILE ||--o{ SALARY_RECORD : earns
  SALARY_RECORD ||--o{ SALARY_PAYMENT : paid_by
  SALARY_PAYMENT ||--o| EXPENSE : books
  USER ||--o{ NOTIFICATION : receives
  USER ||--o{ WHATSAPP_MESSAGE_LOG : sent
  USER ||--o{ AI_CONVERSATION : owns
  AI_CONVERSATION ||--o{ AI_MESSAGE : contains
```

## Rules

- UUID keys and created/updated timestamps on domain records.
- Money is Decimal. Financial rows are never edited or deleted; corrections are new rows.
- People are deactivated through status, not deleted. Foreign keys use PROTECT for history.
- Assessments keep every attempt. Attendance is unique per (session, student).
- Retention periods: **to be decided with the academy** before real data is loaded.
