from datetime import date, time

from django.conf import settings
from django.core import signing
from django.db import transaction
from django.utils import timezone
from rest_framework import serializers
from rest_framework.decorators import action
from rest_framework.exceptions import PermissionDenied, ValidationError
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.core import audit
from apps.core.api import LabelSerializer, Resource, has_any, serializer_for, value_of
from apps.core.scope import academic_rows, require_enrolled, require_teaches
from apps.messaging.services import notify_family
from apps.people.models import StaffProfile, StudentProfile

from .models import (Assessment, AssessmentResult, Attendance, AttendanceCorrection, ClassSession,
                     DailyActivity, LeaveRequest, ResultRevision, StaffAttendance, StaffEvaluation, StaffTask)

RECORD = ("academics.record", "academics.manage")
QR_SALT = "class-attendance"


def roster(batch):
    return StudentProfile.objects.filter(enrolments__batch=batch, enrolments__status="active").order_by("full_name")


def set_attendance(session, student, status):
    row, created = Attendance.objects.get_or_create(session=session, student=student, defaults={"status": status})
    if created and status == "absent":
        notify_family(student, "attendance", "Marked absent", f"{student.full_name} was absent on {session.date}.")
    return row, created


def request_rows(request):
    rows = request.data.get("rows")
    if not isinstance(rows, list) or not all(isinstance(r, dict) for r in rows):
        raise ValidationError({"rows": "Send a list of objects."})
    return rows


class SessionViewSet(Resource):
    queryset = ClassSession.objects.select_related("batch__course", "trainer")
    serializer_class = serializer_for(ClassSession, read_only=["trainer"])
    write_codes = RECORD
    filter_params = ("batch", "date")

    def scope(self, queryset):
        return academic_rows(self.request.user, queryset, "batch", manage_codes=("academics.manage", "attendance.manage"))

    def check(self, data, instance):
        require_teaches(self.request.user, value_of(data, instance, "batch"))
        if instance and "batch" in data and data["batch"] != instance.batch:
            raise ValidationError("A class cannot be moved to another batch.")

    def stamp(self):
        return {"trainer": self.request.user}

    def _teaching_session(self):
        session = self.get_object()
        if not has_any(self.request.user, RECORD):
            raise PermissionDenied()
        require_teaches(self.request.user, session.batch)
        return session

    @action(detail=True)
    def roster(self, request, pk=None):
        session = self._teaching_session()
        marks = dict(session.attendance.values_list("student_id", "status"))
        activity = {a.student_id: a for a in session.activity_rows.all()}
        return Response([{
            "student": str(s.pk), "code": s.student_code, "name": s.full_name, "status": marks.get(s.pk),
            "participation": activity[s.pk].participation if s.pk in activity else None,
            "homework_done": activity[s.pk].homework_done if s.pk in activity else False,
            "remarks": activity[s.pk].remarks if s.pk in activity else "",
        } for s in roster(session.batch)])

    @action(detail=True, methods=["post"])
    @transaction.atomic
    def mark(self, request, pk=None):
        """First-time marking. Changes to saved attendance go through a correction request."""
        session = self._teaching_session()
        students = {str(s.pk): s for s in roster(session.batch)}
        saved = skipped = 0
        for row in request_rows(request):
            student = students.get(str(row.get("student")))
            if not student:
                raise ValidationError("A student is not enrolled in this batch.")
            status = row.get("status")
            if status:
                if status not in ("present", "absent", "late", "leave"):
                    raise ValidationError({"status": "Unknown status."})
                _, created = set_attendance(session, student, status)
                saved += created
                skipped += not created
            if row.get("participation"):
                try:
                    level = int(row["participation"])
                except (TypeError, ValueError):
                    level = 0
                if not 1 <= level <= 5:
                    raise ValidationError({"participation": "Use 1 to 5."})
                DailyActivity.objects.update_or_create(session=session, student=student, defaults={
                    "participation": level, "homework_done": bool(row.get("homework_done")),
                    "remarks": str(row.get("remarks", ""))[:500]})
        audit.record(request.user, "attendance.mark", session)
        return Response({"saved": saved, "already_marked": skipped})

    @action(detail=True)
    def qr(self, request, pk=None):
        session = self._teaching_session()
        if session.date != timezone.localdate():
            raise ValidationError("QR attendance works only on the day of the class.")
        return Response({"token": signing.dumps(str(session.pk), salt=QR_SALT), "expires_in": 600})


class QRCheckInView(APIView):
    def post(self, request):
        student = StudentProfile.objects.filter(user=request.user).first()
        if not student:
            raise PermissionDenied("Only students can check in.")
        try:
            pk = signing.loads(str(request.data.get("token", "")), salt=QR_SALT, max_age=600)
        except signing.BadSignature:
            raise ValidationError("This code is invalid or has expired.")
        session = ClassSession.objects.get(pk=pk)
        require_enrolled(student, session.batch)
        row, _ = set_attendance(session, student, "present")
        return Response({"status": row.status, "class": str(session)})


class AttendanceViewSet(Resource):
    queryset = Attendance.objects.select_related("student", "session__batch").order_by("-session__date", "student__full_name")
    serializer_class = serializer_for(Attendance)
    filter_params = ("student", "session", "status", "session__batch", "session__date__gte", "session__date__lte")

    def scope(self, queryset):
        return academic_rows(self.request.user, queryset, "session__batch", "student",
                             manage_codes=("academics.manage", "attendance.manage"))


class CorrectionViewSet(Resource):
    queryset = AttendanceCorrection.objects.select_related("attendance__student", "attendance__session__batch")
    serializer_class = serializer_for(AttendanceCorrection,
                                      read_only=["state", "requested_by", "decided_by", "previous_status"])
    write_codes = RECORD + ("attendance.manage",)
    filter_params = ("state",)
    http_method_names = ["get", "post"]

    def scope(self, queryset):
        if self.request.user.has_code("attendance.manage"):
            return queryset
        return queryset.filter(requested_by=self.request.user)

    def check(self, data, instance):
        require_teaches(self.request.user, data["attendance"].session.batch, "attendance.manage")

    def stamp(self):
        return {"requested_by": self.request.user}

    @action(detail=True, methods=["post"])
    @transaction.atomic
    def decide(self, request, pk=None):
        if not request.user.has_code("attendance.manage"):
            raise PermissionDenied()
        item = AttendanceCorrection.objects.select_for_update().get(pk=self.get_object().pk)
        if item.state != "pending":
            raise ValidationError("Already decided.")
        item.state = "approved" if request.data.get("approve") in (True, "true") else "rejected"
        item.decided_by = request.user
        if item.state == "approved":
            item.previous_status = item.attendance.status
            item.attendance.status = item.requested_status
            item.attendance.save()
        item.save()
        audit.record(request.user, f"attendance.correction_{item.state}", item.attendance)
        return Response({"state": item.state})


class ActivityViewSet(Resource):
    queryset = DailyActivity.objects.select_related("student", "session__batch").order_by("-session__date")
    serializer_class = serializer_for(DailyActivity)
    filter_params = ("student", "session")

    def scope(self, queryset):
        return academic_rows(self.request.user, queryset, "session__batch", "student")


class AssessmentViewSet(Resource):
    queryset = Assessment.objects.select_related("batch__course")
    serializer_class = serializer_for(Assessment)
    write_codes = RECORD
    filter_params = ("batch", "skill")

    def scope(self, queryset):
        return academic_rows(self.request.user, queryset, "batch")

    def check(self, data, instance):
        require_teaches(self.request.user, value_of(data, instance, "batch"))
        if instance and instance.results.exists() and any(
                k in data and data[k] != getattr(instance, k) for k in ("batch", "max_marks", "skill")):
            raise ValidationError("Marks are recorded; batch, skill and maximum marks are locked.")

    @action(detail=True, methods=["get", "post"])
    @transaction.atomic
    def marks(self, request, pk=None):
        assessment = self.get_object()
        if not has_any(request.user, RECORD):
            raise PermissionDenied()
        require_teaches(request.user, assessment.batch)
        students = {str(s.pk): s for s in roster(assessment.batch)}
        existing = {str(r.student_id): r for r in assessment.results.select_for_update()}
        if request.method == "GET":
            return Response([{"student": k, "code": s.student_code, "name": s.full_name,
                              "marks": existing[k].marks if k in existing else None,
                              "remarks": existing[k].remarks if k in existing else ""}
                             for k, s in students.items()])
        field = serializers.DecimalField(max_digits=6, decimal_places=2, min_value=0, max_value=assessment.max_marks)
        saved = 0
        for row in request_rows(request):
            if row.get("marks") in (None, ""):
                continue
            student = students.get(str(row.get("student")))
            if not student:
                raise ValidationError("A student is not enrolled in this batch.")
            marks = field.run_validation(row["marks"])
            remarks = str(row.get("remarks", ""))[:500]
            result = existing.get(str(student.pk))
            if not result:
                AssessmentResult.objects.create(assessment=assessment, student=student, marks=marks, remarks=remarks)
                notify_family(student, "examinations", "New result", f"{assessment.title}: {marks}/{assessment.max_marks}")
                saved += 1
            elif (result.marks, result.remarks) != (marks, remarks):
                ResultRevision.objects.create(result=result, marks=result.marks, remarks=result.remarks, changed_by=request.user)
                result.marks, result.remarks = marks, remarks
                result.save()
                saved += 1
        audit.record(request.user, "assessment.marks", assessment)
        return Response({"saved": saved})


class ResultViewSet(Resource):
    queryset = AssessmentResult.objects.select_related("student", "assessment").order_by("-assessment__date")
    serializer_class = serializer_for(AssessmentResult)
    filter_params = ("student", "assessment")

    def scope(self, queryset):
        return academic_rows(self.request.user, queryset, "assessment__batch", "student")


# ---------- staff work ----------

def own_staff(user):
    staff = StaffProfile.objects.filter(user=user).first()
    if not staff:
        raise PermissionDenied("This account has no staff profile.")
    return staff


class OwnOrManaged(Resource):
    """Staff see their own rows; managers see everyone's."""

    def scope(self, queryset):
        if self.request.user.has_code("staff.manage"):
            return queryset
        return queryset.filter(staff__user=self.request.user)


class StaffAttendanceViewSet(OwnOrManaged):
    queryset = StaffAttendance.objects.select_related("staff__user")
    serializer_class = serializer_for(StaffAttendance)
    filter_params = ("staff", "date__gte", "date__lte")
    http_method_names = ["get", "post"]

    def create(self, request, *args, **kwargs):
        raise PermissionDenied("Use check-in and check-out.")

    @action(detail=False, methods=["post"], url_path="check-in")
    def check_in(self, request):
        now = timezone.localtime()
        _, created = StaffAttendance.objects.get_or_create(
            staff=own_staff(request.user), date=now.date(),
            defaults={"check_in": now, "is_late": now.time() > time.fromisoformat(settings.STAFF_LATE_AFTER)})
        return Response({"detail": "Checked in." if created else "Already checked in today."})

    @action(detail=False, methods=["post"], url_path="check-out")
    def check_out(self, request):
        changed = StaffAttendance.objects.filter(staff=own_staff(request.user), date=timezone.localdate(),
                                                 check_out=None).update(check_out=timezone.now())
        if not changed:
            raise ValidationError("Check in first, or you have already checked out.")
        return Response({"detail": "Checked out."})


class LeaveViewSet(OwnOrManaged):
    own_create = True
    queryset = LeaveRequest.objects.select_related("staff__user")
    serializer_class = serializer_for(LeaveRequest, read_only=["state", "decided_by", "staff"])
    http_method_names = ["get", "post"]
    filter_params = ("state",)

    def create(self, request, *args, **kwargs):
        data = self.get_serializer(data=request.data)
        data.is_valid(raise_exception=True)
        if data.validated_data["end_date"] < data.validated_data["start_date"]:
            raise ValidationError({"end_date": "Must not be before the start date."})
        data.save(staff=own_staff(request.user))
        return Response(data.data, status=201)

    @action(detail=True, methods=["post"])
    def decide(self, request, pk=None):
        item = self.get_object()
        if not request.user.has_code("staff.manage") or item.staff.user_id == request.user.pk:
            raise PermissionDenied("Another manager must decide this request.")
        if item.state != "pending":
            raise ValidationError("Already decided.")
        item.state = "approved" if request.data.get("approve") in (True, "true") else "rejected"
        item.decided_by = request.user
        item.save()
        audit.record(request.user, f"leave.{item.state}", item)
        return Response({"state": item.state})


class TaskViewSet(OwnOrManaged):
    queryset = StaffTask.objects.select_related("staff__user")
    serializer_class = serializer_for(StaffTask)
    write_codes = ("staff.manage",)
    filter_params = ("staff", "done")

    @action(detail=True, methods=["post"])
    def complete(self, request, pk=None):
        item = self.get_object()
        item.done = True
        item.save()
        return Response({"done": True})


class EvaluationViewSet(OwnOrManaged):
    queryset = StaffEvaluation.objects.select_related("staff__user").order_by("-month")
    serializer_class = type("EvaluationSerializer", (serializer_for(StaffEvaluation, read_only=["approved_by"]),),
                            {"validate_month": lambda self, value: value.replace(day=1)})
    write_codes = ("staff.manage",)

    def scope(self, queryset):
        if self.request.user.has_code("staff.manage"):
            return queryset
        return queryset.filter(staff__user=self.request.user, approved_by__isnull=False)

    def check(self, data, instance):
        staff = value_of(data, instance, "staff")
        if instance and (instance.approved_by or staff != instance.staff):
            raise ValidationError("An approved or reassigned evaluation cannot be saved.")
        if staff.user_id == self.request.user.pk:
            raise PermissionDenied("You cannot evaluate yourself.")

    @action(detail=True, methods=["post"])
    def approve(self, request, pk=None):
        item = self.get_object()
        if not request.user.has_code("staff.manage") or item.staff.user_id == request.user.pk:
            raise PermissionDenied()
        item.approved_by = request.user
        item.save()
        return Response({"detail": "Approved."})
