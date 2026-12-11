from django.urls import path
from rest_framework.routers import SimpleRouter

from apps.academics import api as academics
from apps.core.views import AuditLogViewSet
from apps.finance import api as finance
from apps.insights import api as insights
from apps.insights import staff as staff_insights
from apps.lms import api as lms
from apps.messaging import api as messaging
from apps.people import api as people
from apps.records import daily, performance
from apps.people.views import StudentViewSet
from apps.records import api as records

router = SimpleRouter()
for prefix, view in {
    "students": StudentViewSet, "staff": people.StaffViewSet, "parents": people.ParentViewSet,
    "guardians": people.GuardianViewSet, "enquiries": people.EnquiryViewSet, "departments": people.DepartmentViewSet,
    "roles": people.RoleViewSet, "access-requests": people.AccessRequestViewSet,
    "courses": academics.CourseViewSet, "batches": academics.BatchViewSet, "timetable": academics.TimetableViewSet,
    "assignments-staff": academics.StaffAssignmentViewSet, "enrolments": academics.EnrolmentViewSet,
    "sessions": records.SessionViewSet, "attendance": records.AttendanceViewSet, "corrections": records.CorrectionViewSet,
    "activities": records.ActivityViewSet, "assessments": records.AssessmentViewSet, "results": records.ResultViewSet,
    "staff-attendance": records.StaffAttendanceViewSet, "leave": records.LeaveViewSet, "tasks": records.TaskViewSet,
    "evaluations": records.EvaluationViewSet,
    "invoices": finance.InvoiceViewSet, "payments": finance.PaymentViewSet, "refunds": finance.RefundViewSet,
    "expenses": finance.ExpenseViewSet, "income": finance.IncomeViewSet, "salaries": finance.SalaryViewSet,
    "modules": lms.ModuleViewSet, "lessons": lms.LessonViewSet, "quizzes": lms.QuizViewSet,
    "questions": lms.QuestionViewSet, "quiz-attempts": lms.AttemptViewSet, "coursework": lms.AssignmentViewSet,
    "submissions": lms.SubmissionViewSet, "certificates": lms.CertificateViewSet,
    "announcements": messaging.AnnouncementViewSet, "notifications": messaging.NotificationViewSet,
    "whatsapp": messaging.WhatsAppViewSet, "reports": insights.ReportViewSet, "audit-log": AuditLogViewSet,
}.items():
    router.register(prefix, view, basename=prefix)

urlpatterns = [
    path("auth/register/", people.RegisterView.as_view()),
    path("students/<uuid:pk>/create-login/", people.StudentLoginView.as_view()),
    path("accounts/status/", people.AccountStatusView.as_view()),
    path("accounts/change-password/", people.ChangePasswordView.as_view()),
    path("attendance/qr/", records.QRCheckInView.as_view()),
    path("performance/", performance.PerformanceView.as_view()),
    path("performance/<uuid:pk>/", performance.PerformanceDetailView.as_view()),
    path("day-attendance/roster/", daily.RosterView.as_view()),
    path("day-attendance/mark/", daily.MarkView.as_view()),
    path("day-attendance/summary/", daily.SummaryView.as_view()),
    path("day-attendance/history/", daily.HistoryView.as_view()),
    path("payments/verify/", finance.VerifyPaymentView.as_view()),
    path("payments/webhook/", finance.RazorpayWebhook.as_view()),
    path("finance/summary/", finance.FinanceSummaryView.as_view()),
    path("finance/export/", finance.FinanceExportView.as_view()),
    path("videos/upload-url/", lms.VideoUploadView.as_view()),
    path("courses/<uuid:pk>/outline/", lms.CourseOutlineView.as_view()),
    path("quiz-attempts/<uuid:pk>/submit/", lms.SubmitQuizView.as_view()),
    path("certificates/verify/<str:code>/", lms.VerifyCertificateView.as_view()),
    path("notification-preferences/", messaging.PreferenceView.as_view()),
    path("whatsapp/webhook/", messaging.WhatsAppWebhook.as_view()),
    path("analytics/overview/", insights.OverviewView.as_view()),
    path("analytics/staff-overview/", staff_insights.StaffOverviewView.as_view()),
    path("analytics/staff/<uuid:pk>/", staff_insights.StaffAnalyticsView.as_view()),
    path("analytics/student/<uuid:pk>/", insights.StudentAnalyticsView.as_view()),
    path("analytics/student/<uuid:pk>/report.pdf", insights.StudentReportPDF.as_view()),
    path("analytics/student/<uuid:pk>/generate-report/", insights.GenerateReportView.as_view()),
    path("ml/train/", insights.TrainModelView.as_view()),
    path("ml/student/<uuid:pk>/predictions/", insights.PredictionView.as_view()),
    path("ai/chat/", insights.ChatView.as_view()),
    *router.urls,
]
