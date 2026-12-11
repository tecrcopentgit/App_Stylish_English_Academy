"""Which batches and students a user may act on."""
from django.db.models import Q
from rest_framework.exceptions import PermissionDenied, ValidationError

from apps.academics.models import Batch, Enrolment
from apps.people.access import visible_students

ALL_BATCH_CODES = ("academics.manage", "attendance.manage", "batches.manage", "students.view_all", "students.view_basic")


def taught_batches(user):
    return Batch.objects.filter(staff_assignments__staff__user=user,
                                staff_assignments__ended_on__isnull=True)


def visible_batches(user):
    if any(user.has_code(c) for c in ALL_BATCH_CODES):
        return Batch.objects.all()
    if user.role_slug in ("student", "parent"):
        return Batch.objects.filter(enrolments__student__in=visible_students(user),
                                    enrolments__status="active").distinct()
    return taught_batches(user).distinct()


def require_teaches(user, batch, manage_code="academics.manage"):
    if not user.has_code(manage_code) and not taught_batches(user).filter(pk=batch.pk).exists():
        raise PermissionDenied("You are not assigned to this batch.")


def require_enrolled(student, batch):
    if not Enrolment.objects.filter(student=student, batch=batch, status="active").exists():
        raise ValidationError(f"{student} is not enrolled in {batch}.")


def academic_rows(user, queryset, batch_path, student_path=None, manage_codes=("academics.manage",)):
    """Managers see all; trainers see their batches; students and parents see their own rows."""
    if any(user.has_code(c) for c in manage_codes):
        return queryset
    if user.role_slug in ("student", "parent"):
        if student_path:
            return queryset.filter(**{f"{student_path}__in": visible_students(user)})
        return queryset.filter(**{f"{batch_path}__in": visible_batches(user)})
    return queryset.filter(Q(**{f"{batch_path}__in": taught_batches(user)}))
