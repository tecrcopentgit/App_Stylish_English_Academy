"""Daily presence: staff mark the students under their care, admin can mark anyone and sees the totals."""
from datetime import datetime, timedelta

from django.db import transaction
from django.db.models import Count, Q
from django.utils import timezone
from rest_framework.exceptions import PermissionDenied, ValidationError
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.core import audit
from apps.messaging.services import notify_family
from apps.people.access import visible_students
from apps.people.models import StaffProfile, StudentProfile

from .models import ATTENDANCE, DayAttendance

STATUSES = [s for s, _ in ATTENDANCE]


def parse_day(value):
    if not value:
        return timezone.localdate()
    try:
        return datetime.strptime(str(value), "%Y-%m-%d").date()
    except ValueError:
        raise ValidationError({"date": "Use the format YYYY-MM-DD."})


def markable(user):
    """Students this person may mark: everyone for attendance managers, else only the ones under their care."""
    if user.has_code("attendance.manage"):
        return visible_students(user).filter(status="active")
    if user.has_code("attendance.mark"):
        return StudentProfile.objects.filter(assigned_staff__user=user, status="active")
    raise PermissionDenied()


class RosterView(APIView):
    """GET ?date=&staff=<id|me|none>: who can be marked today, with any mark already saved."""

    def get(self, request):
        day = parse_day(request.query_params.get("date"))
        students = markable(request.user).select_related("assigned_staff__user")
        staff = request.query_params.get("staff")
        if staff == "me":
            students = students.filter(assigned_staff__user=request.user)
        elif staff == "none":
            students = students.filter(assigned_staff__isnull=True)
        elif staff:
            students = students.filter(assigned_staff_id=staff)
        marks = {m.student_id: m for m in DayAttendance.objects.filter(date=day, student__in=students)}
        rows = [{
            "student": str(s.pk), "code": s.student_code, "name": s.full_name, "standard": s.standard,
            "photo": request.build_absolute_uri(s.photo.url) if s.photo else None,
            "staff": s.assigned_staff.user.full_name if s.assigned_staff_id else None,
            "status": marks[s.pk].status if s.pk in marks else None,
            "note": marks[s.pk].note if s.pk in marks else "",
        } for s in students.order_by("full_name")]
        return Response({"date": str(day), "rows": rows})


class MarkView(APIView):
    """POST {date, marks: [{student, status, note?}]}. Saving again for the same day corrects the mark."""

    @transaction.atomic
    def post(self, request):
        day = parse_day(request.data.get("date"))
        if day > timezone.localdate():
            raise ValidationError({"date": "Attendance cannot be marked for a future day."})
        marks = request.data.get("marks")
        if not isinstance(marks, list) or not marks or not all(isinstance(m, dict) for m in marks):
            raise ValidationError({"marks": "Send a list of marks."})
        if len(marks) > 500:
            raise ValidationError({"marks": "Send at most 500 marks at a time."})
        allowed = {str(s.pk): s for s in markable(request.user)}
        saved = 0
        for item in marks:
            student = allowed.get(str(item.get("student")))
            if not student:
                raise PermissionDenied("You can only mark students who are under your care.")
            status = item.get("status")
            if status not in STATUSES:
                raise ValidationError({"status": f"Use one of: {', '.join(STATUSES)}."})
            note = str(item.get("note") or "")[:200]
            before = DayAttendance.objects.filter(student=student, date=day).values_list("status", flat=True).first()
            DayAttendance.objects.update_or_create(
                student=student, date=day, defaults={"status": status, "note": note, "marked_by": request.user})
            if status == "absent" and before != "absent":
                notify_family(student, "attendance", "Marked absent", f"{student.full_name} was absent on {day}.")
            audit.record(request.user, "attendance.day_mark", student)
            saved += 1
        return Response({"detail": f"Attendance saved for {saved} students.", "saved": saved})


class SummaryView(APIView):
    """Admin view: totals for a day, a breakdown per staff member and the last seven days."""

    def get(self, request):
        if not request.user.has_code("attendance.manage"):
            raise PermissionDenied()
        day = parse_day(request.query_params.get("date"))
        active = StudentProfile.objects.filter(status="active")
        marks = DayAttendance.objects.filter(date=day, student__in=active)

        def counts(rows, total):
            by = {r["status"]: r["n"] for r in rows.values("status").annotate(n=Count("id"))}
            done = sum(by.values())
            return {"total": total, **{s: by.get(s, 0) for s in STATUSES}, "unmarked": total - done}

        overall = counts(marks, active.count())
        per_staff = []
        for staff in StaffProfile.objects.exclude(status="left").select_related("user").order_by("user__full_name"):
            mine = active.filter(assigned_staff=staff)
            if mine.exists():
                per_staff.append({"staff": str(staff.pk), "name": staff.user.full_name,
                                  **counts(marks.filter(student__in=mine), mine.count())})
        loose = active.filter(assigned_staff__isnull=True)
        if loose.exists():
            per_staff.append({"staff": None, "name": "Not assigned", **counts(marks.filter(student__in=loose), loose.count())})
        trend = []
        for back in range(6, -1, -1):
            d = day - timedelta(days=back)
            rows = DayAttendance.objects.filter(date=d, student__in=active)
            tally = rows.aggregate(present=Count("id", filter=Q(status__in=["present", "late"])), total=Count("id"))
            trend.append({"date": str(d), "marked": tally["total"],
                          "rate": round(100 * tally["present"] / tally["total"]) if tally["total"] else None})
        return Response({"date": str(day), **overall, "by_staff": per_staff, "trend": trend})


class HistoryView(APIView):
    """GET ?student=<id>&days=60: one student's recent marks and attendance rate."""

    def get(self, request):
        student = visible_students(request.user).filter(pk=request.query_params.get("student")).first()
        if not student:
            raise ValidationError({"student": "Student not found."})
        try:
            days = min(int(request.query_params.get("days", 60)), 365)
        except ValueError:
            raise ValidationError({"days": "Give a whole number."})
        rows = list(DayAttendance.objects.filter(student=student, date__gte=timezone.localdate() - timedelta(days=days))
                    .order_by("-date").values("date", "status", "note"))
        counted = [r for r in rows if r["status"] != "leave"]
        present = sum(1 for r in counted if r["status"] in ("present", "late"))
        return Response({"rate": round(100 * present / len(counted)) if counted else None, "rows": rows})
