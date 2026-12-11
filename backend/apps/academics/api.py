from datetime import date

from django.db import transaction
from django.db.models import Q
from rest_framework.decorators import action
from rest_framework.exceptions import NotFound, PermissionDenied, ValidationError
from rest_framework.response import Response

from apps.core.api import Resource, has_any, serializer_for, value_of
from apps.core.scope import visible_batches
from apps.people.access import visible_students

from .models import Batch, Course, Enrolment, StaffAssignment, TimetableSlot

ENROL_CODES = ("enrolments.manage", "students.manage", "batches.manage")


class CourseViewSet(Resource):
    queryset = Course.objects.order_by("title")
    serializer_class = serializer_for(Course)
    write_codes = ("courses.manage",)
    search_fields = ["title"]
    filter_params = ("mode",)

    def scope(self, queryset):
        user = self.request.user
        if user.role_slug in ("student", "parent"):
            return queryset.filter(Q(is_published=True) | Q(enrolments__student__in=visible_students(user))).distinct()
        return queryset

    @action(detail=True, methods=["post"])
    @transaction.atomic
    def enrol(self, request, pk=None):
        """Self-service enrolment. Paid courses open once the fee is paid."""
        from apps.finance.models import Invoice

        if request.user.role_slug not in ("student", "parent"):
            raise PermissionDenied()
        course = self.get_object()
        students = visible_students(request.user)
        wanted = request.data.get("student")
        student = students.filter(student_code=wanted).first() if wanted else students.first()
        if not student:
            raise NotFound("No student record is linked to this account.")
        if not course.is_published or course.mode == "offline":
            raise ValidationError("Contact the academy to join this course.")
        if Enrolment.objects.filter(student=student, course=course, status="active").exists():
            raise ValidationError("Already enrolled.")
        if course.price > 0:
            fees = list(Invoice.objects.filter(student=student, course=course, kind="course", cancelled=False))
            invoice = next((i for i in fees if i.balance > 0), None)
            if not invoice:
                remaining = course.price - sum(i.paid + i.discount for i in fees)
                if remaining <= 0:
                    Enrolment.objects.create(student=student, course=course, enrolled_on=date.today())
                    return Response({"detail": "Enrolled."}, status=201)
                invoice = Invoice.objects.create(student=student, course=course, title=course.title,
                                                 amount=remaining, due_date=date.today())
            return Response({"detail": "Pay the fee under Fees to open the course.", "invoice": str(invoice.pk)})
        Enrolment.objects.create(student=student, course=course, enrolled_on=date.today())
        return Response({"detail": "Enrolled."}, status=201)


class BatchViewSet(Resource):
    queryset = Batch.objects.select_related("course").order_by("course__title", "name")
    serializer_class = serializer_for(Batch)
    write_codes = ("batches.manage",)
    filter_params = ("course",)
    search_fields = ["name", "course__title"]

    def scope(self, queryset):
        return queryset.filter(pk__in=visible_batches(self.request.user))


class TimetableViewSet(Resource):
    queryset = TimetableSlot.objects.select_related("batch__course")
    serializer_class = serializer_for(TimetableSlot)
    write_codes = ("batches.manage",)
    allow_delete = True
    filter_params = ("batch", "weekday")

    def scope(self, queryset):
        return queryset.filter(batch__in=visible_batches(self.request.user))


class StaffAssignmentViewSet(Resource):
    queryset = StaffAssignment.objects.select_related("staff__user", "batch__course")
    serializer_class = serializer_for(StaffAssignment)
    read_codes = write_codes = ("batches.manage",)
    filter_params = ("batch", "staff")


class EnrolmentViewSet(Resource):
    queryset = Enrolment.objects.select_related("student", "course", "batch__course")
    serializer_class = serializer_for(Enrolment)
    write_codes = ENROL_CODES
    filter_params = ("student", "course", "batch", "status")

    def scope(self, queryset):
        return queryset.filter(student__in=visible_students(self.request.user))

    def check(self, data, instance):
        batch, course = value_of(data, instance, "batch"), value_of(data, instance, "course")
        if batch and batch.course_id != course.pk:
            raise ValidationError({"batch": "Batch belongs to a different course."})
        if instance and (("student" in data and data["student"] != instance.student)
                         or ("course" in data and data["course"] != instance.course)):
            raise ValidationError("Create a new enrolment so that history is kept.")
