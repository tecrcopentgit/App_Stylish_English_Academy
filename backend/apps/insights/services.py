from django.conf import settings

from apps.records.models import AssessmentResult, Attendance, DailyActivity, DayAttendance, PerformanceRecord
from ml_engine.analysis import analyse


def result_rows(queryset):
    return [{"student": str(r.student_id), "skill": r.assessment.skill, "date": r.assessment.date,
             "percent": float(r.marks) * 100 / float(r.assessment.max_marks)}
            for r in queryset.select_related("assessment")]


def facts_for(student, batches=None, since=None, until=None):
    """batches limits a trainer to the work done in their own batches."""
    results = AssessmentResult.objects.filter(student=student)
    attendance = Attendance.objects.filter(student=student)
    activities = DailyActivity.objects.filter(student=student)
    if batches is not None:
        results = results.filter(assessment__batch__in=batches)
        attendance = attendance.filter(session__batch__in=batches)
        activities = activities.filter(session__batch__in=batches)
    if since:
        results = results.filter(assessment__date__gte=since)
        attendance = attendance.filter(session__date__gte=since)
        activities = activities.filter(session__date__gte=since)
    if until:
        results = results.filter(assessment__date__lte=until)
        attendance = attendance.filter(session__date__lte=until)
        activities = activities.filter(session__date__lte=until)
    daily = DayAttendance.objects.filter(student=student)
    records = PerformanceRecord.objects.filter(student=student)
    if since:
        daily, records = daily.filter(date__gte=since), records.filter(date__gte=since)
    if until:
        daily, records = daily.filter(date__lte=until), records.filter(date__lte=until)
    statuses = list(attendance.values_list("status", flat=True)) + list(daily.values_list("status", flat=True))
    facts = analyse(result_rows(results), statuses, list(activities.values("homework_done", "participation")),
                    settings.PROGRESS_THRESHOLDS)
    facts.update(performance_block(records, facts["overall_percent"], settings.PROGRESS_THRESHOLDS))
    return facts


KIND_LABELS = {"test": "Tests", "school_exam": "School exams", "talent": "Talents", "skill": "Skills", "other": "Other"}


def performance_block(records, class_percent, thresholds):
    """Tests, school results, talent and skill scores recorded by staff, grouped by kind, plus a combined figure."""
    groups = {}
    for r in records.order_by("date", "created_at"):
        groups.setdefault(r.kind, []).append(r)
    kinds, averages = [], []
    for kind, rows in groups.items():
        percents = [r.percent for r in rows]
        average = round(sum(percents) / len(percents), 1)
        averages.append(average)
        by_subject = {}
        for r in rows:
            by_subject.setdefault(r.subject or r.title, []).append(r.percent)
        kinds.append({
            "kind": kind, "label": KIND_LABELS.get(kind, kind), "count": len(rows), "average": average,
            "latest": percents[-1],
            "trend": None if len(percents) < 3 else ("improving" if percents[-1] - percents[0] > 3 else "declining" if percents[0] - percents[-1] > 3 else "steady"),
            "subjects": [{"name": n, "average": round(sum(v) / len(v), 1), "count": len(v)} for n, v in sorted(by_subject.items())],
            "recent": [{"title": r.title, "subject": r.subject, "percent": r.percent, "score": float(r.score),
                        "max_score": float(r.max_score), "date": str(r.date)} for r in rows[-5:]][::-1],
        })
    pool = averages + ([class_percent] if class_percent is not None else [])
    combined = round(sum(pool) / len(pool), 1) if pool else None
    out = {"performance": kinds, "combined_percent": combined}
    if class_percent is None and combined is not None:
        out["category"] = ("Excellent Progress" if combined >= thresholds["excellent"] else "Good Progress" if combined >= thresholds["good"]
                           else "Developing" if combined >= thresholds["developing"] else "Needs Additional Support")
    return out
