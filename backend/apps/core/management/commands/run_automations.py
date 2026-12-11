"""Daily reminders. Run once a day (cron, Celery beat or a hosting scheduler): python manage.py run_automations"""
from datetime import timedelta

from django.conf import settings
from django.core.management.base import BaseCommand
from django.db.models import Avg, F, FloatField
from django.utils import timezone

from apps.academics.models import Enrolment
from apps.finance.models import Invoice
from apps.messaging.models import Notification
from apps.messaging.services import notify
from apps.people.models import StaffProfile, StudentProfile
from apps.records.models import AssessmentResult, Attendance


def send_once(users, category, title, body, days=7):
    """Skip anyone who already got this exact title recently, so reminders do not repeat daily."""
    since = timezone.now() - timedelta(days=days)
    done = set(Notification.objects.filter(title=title, created_at__gte=since).values_list("user_id", flat=True))
    users = [u for u in users if u and u.pk not in done]
    notify(users, category, title, body)
    return len(users)


def family(student):
    parents = [g.parent.user for g in student.guardians.filter(verified_at__isnull=False).select_related("parent__user")]
    return [student.user, *parents]


def trainers_of(student):
    batches = Enrolment.objects.filter(student=student, status="active", batch__isnull=False).values_list("batch", flat=True)
    return [s.user for s in StaffProfile.objects.filter(assignments__batch__in=batches, assignments__ended_on__isnull=True,
                                                        status="active").distinct().select_related("user")]


class Command(BaseCommand):
    help = "Fee reminders, low attendance alerts and students who need support."

    def handle(self, *args, **options):
        today = timezone.localdate()
        sent = {"fees": 0, "attendance": 0, "support": 0}

        for invoice in Invoice.objects.filter(cancelled=False, due_date__lte=today + timedelta(days=3)).select_related("student"):
            if invoice.balance > 0:
                late = invoice.due_date < today
                sent["fees"] += send_once(
                    family(invoice.student), "fees", f"Fee {'overdue' if late else 'due soon'}: {invoice.title}",
                    f"Rs.{invoice.balance} is {'overdue since' if late else 'due on'} {invoice.due_date:%d %b %Y}.")

        since = today - timedelta(days=30)
        for student in StudentProfile.objects.filter(status="active"):
            rows = Attendance.objects.filter(student=student, session__date__gte=since).exclude(status="leave")
            total = rows.count()
            if total >= 4 and rows.filter(status__in=["present", "late"]).count() * 100 / total < 75:
                sent["attendance"] += send_once(
                    [*family(student), *trainers_of(student)], "attendance", f"Low attendance: {student.full_name}",
                    "Attendance in the last 30 days is below 75%. Please talk to the academy if there is a problem.")
            results = AssessmentResult.objects.filter(student=student)
            if results.count() >= 3:
                average = results.aggregate(a=Avg(F("marks") * 100.0 / F("assessment__max_marks"), output_field=FloatField()))["a"]
                if average is not None and average < settings.PROGRESS_THRESHOLDS["developing"]:
                    sent["support"] += send_once(trainers_of(student), "academic", f"Needs support: {student.full_name}",
                                                 f"Average score is {average:.0f}%. Consider extra practice.")
        self.stdout.write(f"Sent: {sent}")
