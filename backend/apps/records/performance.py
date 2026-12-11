"""Tests, school exam results, talent and skill scores, recorded by staff for the students under their care."""
from decimal import Decimal, InvalidOperation

from django.db import transaction
from django.utils import timezone
from rest_framework.exceptions import NotFound, PermissionDenied, ValidationError
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.core import audit
from apps.messaging.services import notify_family
from apps.people.access import visible_students
from apps.people.models import StudentProfile

from .daily import parse_day
from .models import PerformanceRecord

KINDS = [k for k, _ in PerformanceRecord.Kind.choices]


def recordable(user):
    """Students this person may record results for: everyone for student managers, else only those under their care."""
    if user.has_code("students.manage"):
        return visible_students(user)
    if user.has_code("performance.record"):
        return StudentProfile.objects.filter(assigned_staff__user=user)
    raise PermissionDenied()


def row(r):
    return {"id": str(r.pk), "student": str(r.student_id), "kind": r.kind, "kind_label": r.get_kind_display(),
            "subject": r.subject, "title": r.title, "score": float(r.score), "max_score": float(r.max_score),
            "percent": r.percent, "date": str(r.date), "remarks": r.remarks,
            "recorded_by": r.recorded_by.full_name if r.recorded_by else None}


def clean(data, partial=False):
    out = {}
    if not partial or "kind" in data:
        if data.get("kind") not in KINDS:
            raise ValidationError({"kind": f"Use one of: {', '.join(KINDS)}."})
        out["kind"] = data["kind"]
    if not partial or "title" in data:
        title = str(data.get("title") or "").strip()
        if not title or len(title) > 160:
            raise ValidationError({"title": "Give a title of up to 160 characters."})
        out["title"] = title
    if "subject" in data:
        out["subject"] = str(data.get("subject") or "").strip()[:80]
    if "remarks" in data:
        out["remarks"] = str(data.get("remarks") or "").strip()[:500]
    for key in ("score", "max_score"):
        if not partial or key in data:
            if key == "max_score" and data.get(key) in (None, ""):
                out[key] = Decimal(100)
                continue
            try:
                out[key] = Decimal(str(data.get(key)))
            except InvalidOperation:
                raise ValidationError({key: "Give a number."})
    if "max_score" in out and not (0 < out["max_score"] <= 100000):
        raise ValidationError({"max_score": "Out-of marks must be above 0."})
    if "score" in out and out["score"] < 0:
        raise ValidationError({"score": "Marks cannot be negative."})
    if not partial or "date" in data:
        day = parse_day(data.get("date"))
        if day > timezone.localdate():
            raise ValidationError({"date": "The date cannot be in the future."})
        out["date"] = day
    return out


class PerformanceView(APIView):
    """GET ?student=<id>&kind=: results a person may see. POST: record a new one."""

    def get(self, request):
        records = PerformanceRecord.objects.filter(student__in=visible_students(request.user)).select_related("recorded_by")
        if request.query_params.get("student"):
            records = records.filter(student_id=request.query_params["student"])
        if request.query_params.get("kind") in KINDS:
            records = records.filter(kind=request.query_params["kind"])
        return Response({"results": [row(r) for r in records[:200]]})

    @transaction.atomic
    def post(self, request):
        student = recordable(request.user).filter(pk=request.data.get("student")).first()
        if not student:
            raise PermissionDenied("You can only record results for students under your care.")
        values = clean(request.data)
        if values["score"] > values["max_score"]:
            raise ValidationError({"score": "Marks cannot be above the out-of marks."})
        record = PerformanceRecord.objects.create(student=student, recorded_by=request.user, **values)
        audit.record(request.user, "performance.create", record)
        notify_family(student, "performance", "New result",
                      f"{student.full_name}: {record.title} {record.score}/{record.max_score}.")
        return Response(row(record), status=201)


class PerformanceDetailView(APIView):
    """PATCH or DELETE one result. Only the person who recorded it, or a student manager, may change it."""

    def record(self, request, pk):
        record = PerformanceRecord.objects.filter(pk=pk, student__in=recordable(request.user)).first()
        if not record:
            raise NotFound()
        if record.recorded_by_id != request.user.pk and not request.user.has_code("students.manage"):
            raise PermissionDenied("Only the person who recorded this result can change it.")
        return record

    @transaction.atomic
    def patch(self, request, pk):
        record = self.record(request, pk)
        for key, value in clean(request.data, partial=True).items():
            setattr(record, key, value)
        if record.score > record.max_score:
            raise ValidationError({"score": "Marks cannot be above the out-of marks."})
        record.save()
        audit.record(request.user, "performance.update", record)
        return Response(row(record))

    @transaction.atomic
    def delete(self, request, pk):
        record = self.record(request, pk)
        audit.record(request.user, "performance.delete", record)
        record.delete()
        return Response(status=204)
