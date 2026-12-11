"""Object-level access: the single place that decides which students a user may see."""
from django.db.models import Q

from .models import StudentProfile


def visible_students(user):
    if user.has_code("students.view_all") or user.has_code("students.view_basic"):
        return StudentProfile.objects.all()
    if user.role_slug == "student":
        return StudentProfile.objects.filter(user=user)
    if user.role_slug == "parent":
        return StudentProfile.objects.filter(
            guardians__parent__user=user, guardians__verified_at__isnull=False
        ).distinct()
    if user.has_code("students.view_assigned") or user.has_code("attendance.mark"):
        # students handed to this staff member directly, plus those in the batches they teach
        mine = Q(assigned_staff__user=user)
        if user.has_code("students.view_assigned"):
            mine |= Q(enrolments__status="active", enrolments__batch__staff_assignments__staff__user=user,
                      enrolments__batch__staff_assignments__ended_on__isnull=True)
        return StudentProfile.objects.filter(mine).distinct()
    return StudentProfile.objects.none()
