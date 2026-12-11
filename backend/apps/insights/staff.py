"""Staff performance. Plain, explainable scoring: no model is trained on so few data points."""
from datetime import timedelta

import numpy as np
from django.db.models import Avg, F, FloatField
from django.utils import timezone
from rest_framework.exceptions import NotFound, PermissionDenied
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.academics.models import Enrolment
from apps.core.api import has_any
from apps.finance.models import SalaryRecord
from apps.people.models import StaffProfile, StudentProfile
from apps.records.models import (AssessmentResult, Attendance, ClassSession, DayAttendance, PerformanceRecord,
                                 StaffAttendance, StaffEvaluation, StaffTask)

WINDOW_DAYS = 90


def weekdays_between(start, end):
    days, day = 0, start
    while day <= end:
        days += day.weekday() < 6  # Monday to Saturday
        day += timedelta(days=1)
    return days


def staff_facts(staff):
    today = timezone.localdate()
    since = max(today - timedelta(days=WINDOW_DAYS), staff.joining_date)
    parts = {}  # name -> 0..100, only for what has data

    evaluations = list(StaffEvaluation.objects.filter(staff=staff).order_by("-month")[:6])[::-1]
    scores = [e.score for e in evaluations]
    trend = None
    if len(scores) >= 3:
        slope = float(np.polyfit(range(len(scores)), scores, 1)[0])
        trend = "improving" if slope > 0.15 else "declining" if slope < -0.15 else "steady"
    if scores:
        parts["evaluation"] = round(sum(scores) / len(scores) * 10, 1)

    marks = StaffAttendance.objects.filter(staff=staff, date__gte=since)
    expected = weekdays_between(since, today)
    attendance = round(100 * min(marks.count(), expected) / expected, 1) if expected >= 5 and marks.exists() else None  # no records at all means not tracked, not absent
    if attendance is not None:
        parts["attendance"] = attendance

    tasks = StaffTask.objects.filter(staff=staff)
    done, total = tasks.filter(done=True).count(), tasks.count()
    if total:
        parts["tasks"] = round(100 * done / total, 1)

    teaching = None
    batch_ids = list(staff.assignments.filter(ended_on__isnull=True).values_list("batch_id", flat=True))
    if batch_ids:
        percent = Avg(F("marks") * 100.0 / F("assessment__max_marks"), output_field=FloatField())
        average = AssessmentResult.objects.filter(assessment__batch__in=batch_ids).aggregate(a=percent)["a"]
        rows = Attendance.objects.filter(session__batch__in=batch_ids, session__date__gte=since).exclude(status="leave")
        present = rows.filter(status__in=["present", "late"]).count()
        teaching = {
            "batches": len(batch_ids),
            "students": Enrolment.objects.filter(batch__in=batch_ids, status="active").values("student").distinct().count(),
            "average_student_score": round(average, 1) if average is not None else None,
            "student_attendance": round(100 * present / rows.count(), 1) if rows.count() else None,
            "classes_taken": ClassSession.objects.filter(trainer=staff.user, date__gte=since).count(),
        }
        if teaching["average_student_score"] is not None:
            parts["student_results"] = teaching["average_student_score"]

    # The students this staff member looks after: their recorded results and attendance count towards the staff score.
    assigned = StudentProfile.objects.filter(assigned_staff=staff, status="active")
    own = None
    if assigned.exists():
        percent = Avg(F("score") * 100.0 / F("max_score"), output_field=FloatField())
        record_average = PerformanceRecord.objects.filter(student__in=assigned).aggregate(a=percent)["a"]
        marks = DayAttendance.objects.filter(student__in=assigned, date__gte=since).exclude(status="leave")
        kept = marks.filter(status__in=["present", "late"]).count()
        own = {"students": assigned.count(),
               "average_score": round(record_average, 1) if record_average is not None else None,
               "attendance": round(100 * kept / marks.count(), 1) if marks.exists() else None}
        results = [v for v in (parts.get("student_results"), own["average_score"]) if v is not None]
        if results:
            parts["student_results"] = round(sum(results) / len(results), 1)
        if own["attendance"] is not None:
            parts["student_attendance"] = own["attendance"]

    score = round(sum(parts.values()) / len(parts), 1) if parts else None
    category = None if score is None else "Excellent" if score >= 80 else "Good" if score >= 65 else "Needs support"
    salaries = [{"month": r.month.strftime("%b %Y"), "net": r.net, "paid": hasattr(r, "payment")}
                for r in SalaryRecord.objects.filter(staff=staff).select_related("payment").order_by("-month")[:6]][::-1]
    return {
        "id": str(staff.pk), "name": staff.user.full_name, "staff_code": staff.staff_code,
        "score": score, "category": category, "basis": sorted(parts), "components": parts,
        "evaluations": [{"month": e.month.strftime("%b %Y"), "score": e.score, "remarks": e.remarks} for e in evaluations],
        "trend": trend, "attendance_percent": attendance, "tasks": {"done": done, "total": total},
        "teaching": teaching, "assigned_students": own, "salary_history": salaries,
        "criteria": f"Average of the parts that have data ({', '.join(sorted(parts)) or 'none yet'}), each out of 100. "
                    f"Attendance counts the last {WINDOW_DAYS} days. This is a simple summary, not a verdict on a person.",
    }


def can_see(user, staff):
    return staff.user_id == user.pk or has_any(user, ("staff.manage", "academics.manage"))


class StaffAnalyticsView(APIView):
    def get(self, request, pk):
        staff = StaffProfile.objects.select_related("user").filter(pk=pk).first()
        if not staff:
            raise NotFound()
        if not can_see(request.user, staff):
            raise PermissionDenied()
        facts = staff_facts(staff)
        if not has_any(request.user, ("salary.manage", "salary.view")) and staff.user_id != request.user.pk:
            facts.pop("salary_history")
        return Response(facts)


class StaffOverviewView(APIView):
    def get(self, request):
        if not has_any(request.user, ("staff.manage", "academics.manage")):
            raise PermissionDenied()
        rows = [staff_facts(s) for s in StaffProfile.objects.exclude(status="left").select_related("user")[:100]]
        brief = [{k: r[k] for k in ("id", "name", "staff_code", "score", "category", "trend", "attendance_percent")} for r in rows]
        brief.sort(key=lambda r: (r["score"] is None, -(r["score"] or 0)))
        scored = [r["score"] for r in brief if r["score"] is not None]
        return Response({"staff": brief, "average": round(sum(scored) / len(scored), 1) if scored else None})
