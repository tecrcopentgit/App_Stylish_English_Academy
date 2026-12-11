from datetime import date

from django.db import transaction
from django.db.models import Count
from django.db.models.functions import TruncMonth
from django.utils import timezone
from drf_spectacular.utils import extend_schema
from rest_framework import filters, mixins, viewsets
from rest_framework.decorators import action
from rest_framework.parsers import MultiPartParser
from rest_framework.exceptions import PermissionDenied, ValidationError
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.academics.models import Batch, Course, Enrolment
from apps.accounts.permissions import HasCode
from apps.core import audit

from .access import visible_students
from .models import StaffProfile, StudentProfile
from .serializers import StudentSerializer, StudentSummarySerializer


class StudentViewSet(mixins.ListModelMixin, mixins.RetrieveModelMixin, mixins.CreateModelMixin,
                     mixins.UpdateModelMixin, viewsets.GenericViewSet):
    """No delete: students are deactivated through status so history is kept."""

    queryset = StudentProfile.objects.none()
    filter_backends = [filters.SearchFilter]
    search_fields = ["full_name", "student_code"]
    required_codes = {"create": "students.manage", "update": "students.manage",
                      "partial_update": "students.manage"}

    def get_permissions(self):
        if self.action in ("list", "retrieve", "facets", "assign"):
            return [IsAuthenticated()]  # scoping in get_queryset does the work
        return [HasCode()]

    def get_queryset(self):
        queryset = visible_students(self.request.user).order_by("full_name", "student_code")
        params = self.request.query_params
        if params.get("status"):
            queryset = queryset.filter(status=params["status"])
        if params.get("standard"):
            queryset = queryset.filter(standard__iexact=params["standard"])
        if params.get("gender"):
            queryset = queryset.filter(gender=params["gender"])
        if params.get("assigned_staff") == "me":
            queryset = queryset.filter(assigned_staff__user=self.request.user)
        elif params.get("assigned_staff"):
            queryset = queryset.filter(assigned_staff_id=params["assigned_staff"])
        if params.get("unassigned"):
            queryset = queryset.filter(assigned_staff__isnull=True)
        if params.get("course"):  # the subject / course a student is enrolled in
            queryset = queryset.filter(enrolments__course_id=params["course"],
                                       enrolments__status="active").distinct()
        today = timezone.localdate()
        try:
            if params.get("min_age"):  # born on or before this date
                queryset = queryset.filter(date_of_birth__lte=today.replace(year=today.year - int(params["min_age"]), day=min(today.day, 28)))
            if params.get("max_age"):
                queryset = queryset.filter(date_of_birth__gt=today.replace(year=today.year - int(params["max_age"]) - 1, day=min(today.day, 28)))
        except ValueError:
            raise ValidationError({"age": "Give whole numbers."})
        return queryset

    @action(detail=True, methods=["post"])
    @transaction.atomic
    def assign(self, request, pk=None):
        """Put a student under a staff member's care. Body: {"staff": <staff id> | "me" | null}.

        Admins and anyone who manages students may assign anyone to anyone. Other staff may take an
        unassigned student for themselves, or hand over / release a student already under them."""
        student = self.get_object()
        manager = request.user.has_code("students.manage") or request.user.has_code("staff.manage")
        if not manager and not request.user.has_code("students.assign"):
            raise PermissionDenied()
        wanted = request.data.get("staff")
        mine = StaffProfile.objects.filter(user=request.user).first()
        if wanted == "me":
            if not mine:
                raise ValidationError({"staff": "You do not have a staff profile."})
            target = mine
        elif wanted in (None, ""):
            target = None
        else:
            try:
                target = StaffProfile.objects.exclude(status="left").filter(pk=wanted).first()
            except Exception:
                target = None
            if not target:
                raise ValidationError({"staff": "Choose a current staff member."})
        if not manager:
            under_me = bool(mine and student.assigned_staff_id == mine.pk)
            taking = target == mine and student.assigned_staff_id is None
            if not (under_me or taking):
                raise PermissionDenied("You can take an unassigned student, or hand over one who is under you.")
        student.assigned_staff = target
        student.save(update_fields=["assigned_staff", "updated_at"])
        audit.record(request.user, "student.assign", student)
        return Response({"detail": f"{student.full_name} is now with {target.user.full_name}." if target
                         else f"{student.full_name} is now unassigned.",
                         "assigned_staff": str(target.pk) if target else None})

    @action(detail=False, methods=["get"])
    def facets(self, request):
        """What the filters can offer: classes, genders and courses among the students this user may see."""
        rows = visible_students(request.user)
        courses = Course.objects.filter(enrolments__student__in=rows, enrolments__status="active").distinct()
        return Response({
            "standards": sorted(set(rows.exclude(standard="").values_list("standard", flat=True))),
            "genders": [g for g, _ in StudentProfile.Gender.choices],
            "courses": [{"id": str(c.id), "name": c.title} for c in courses.order_by("title")],
        })

    def get_serializer_class(self):
        user = self.request.user
        if user.is_authenticated and (user.has_code("students.view_all")
                                      or user.role_slug in ("student", "parent")):
            return StudentSerializer
        return StudentSummarySerializer

    def get_serializer_context(self):
        return {**super().get_serializer_context(), "request": self.request}

    @action(detail=True, methods=["post"], parser_classes=[MultiPartParser])
    def photo(self, request, pk=None):
        """Upload a student photo (JPEG or PNG, up to 2 MB). Only people who manage students."""
        from .api import save_photo

        student = self.get_object()
        if not request.user.has_code("students.manage"):
            raise PermissionDenied()
        save_photo(student, request.FILES.get("photo"))
        audit.record(request.user, "student.photo", student)
        return Response({"photo": request.build_absolute_uri(student.photo.url)})

    @transaction.atomic
    def perform_create(self, serializer):
        audit.record(self.request.user, "student.create", serializer.save())

    @transaction.atomic
    def perform_update(self, serializer):
        audit.record(self.request.user, "student.update", serializer.save())


class DashboardView(APIView):
    permission_classes = [HasCode]
    required_codes = {"get": "dashboard.view"}

    @extend_schema(responses=dict)
    def get(self, request):
        today = timezone.localdate()
        month_start = today.replace(day=1)
        index = today.year * 12 + today.month - 1
        months = [date((index - i) // 12, (index - i) % 12 + 1, 1) for i in range(5, -1, -1)]
        counts = {
            row["month"]: row["total"]
            for row in StudentProfile.objects.exclude(status="enquiry")
            .filter(admission_date__gte=months[0], admission_date__lte=today)
            .annotate(month=TruncMonth("admission_date"))
            .values("month").annotate(total=Count("id")).order_by()
        }
        active = Enrolment.objects.filter(status="active")
        return Response({
            "total_students": StudentProfile.objects.exclude(status="enquiry").count(),
            "active_students": StudentProfile.objects.filter(status="active").count(),
            "new_admissions": StudentProfile.objects.exclude(status="enquiry")
            .filter(admission_date__gte=month_start, admission_date__lte=today).count(),
            "total_staff": StaffProfile.objects.exclude(status="left").count(),
            "active_trainers": StaffProfile.objects.filter(
                status="active", user__role__slug="english_trainer").count(),
            "total_courses": Course.objects.count(),
            "active_batches": Batch.objects.filter(is_active=True).count(),
            "online_enrolments": active.filter(course__mode="online").count(),
            "offline_enrolments": active.filter(course__mode="offline").count(),
            "hybrid_enrolments": active.filter(course__mode="hybrid").count(),
            **finance_cards(request.user, month_start),
            **academic_cards(today),
            "admission_trend": [{"month": m.strftime("%b %Y"), "admissions": counts.get(m, 0)} for m in months],
        })


def finance_cards(user, month_start):
    if not user.has_code("finance.view"):
        return {}
    from apps.finance.api import totals

    month = totals(month_start, None)
    return {"monthly_revenue": month["income"], "monthly_expenses": month["expenses"],
            "outstanding_fees": month["outstanding"], "monthly_salary": month["salary"]}


def academic_cards(today):
    from django.db.models import Avg, F, FloatField

    from apps.records.models import AssessmentResult, Attendance

    marks = Attendance.objects.filter(session__date=today)
    average = AssessmentResult.objects.aggregate(
        a=Avg(F("marks") * 100.0 / F("assessment__max_marks"), output_field=FloatField()))["a"]
    from apps.records.models import DayAttendance

    daily = DayAttendance.objects.filter(date=today)  # marks from the daily attendance screen count too
    here = marks.filter(status__in=["present", "late"]).count() + daily.filter(status__in=["present", "late"]).count()
    return {"attendance_today": f"{here}/{marks.count() + daily.count()}",
            "average_score": round(average, 1) if average is not None else None}
