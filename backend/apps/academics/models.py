from django.db import models

from apps.core.models import BaseModel, Branch
from apps.people.models import StaffProfile, StudentProfile


class Course(BaseModel):
    class Mode(models.TextChoices):
        ONLINE = "online"
        OFFLINE = "offline"
        HYBRID = "hybrid"

    title = models.CharField(max_length=160)
    slug = models.SlugField(max_length=170, unique=True)
    description = models.TextField(blank=True)
    mode = models.CharField(max_length=10, choices=Mode.choices)
    price = models.DecimalField(max_digits=10, decimal_places=2, default=0)
    is_published = models.BooleanField(default=False)
    level = models.CharField(max_length=20, blank=True, choices=[("beginner", "Beginner"), ("intermediate", "Intermediate"), ("advanced", "Advanced")])
    duration_weeks = models.PositiveSmallIntegerField(null=True, blank=True)
    objectives = models.TextField(blank=True)
    thumbnail_url = models.URLField(blank=True)

    class Meta:
        constraints = [models.CheckConstraint(condition=models.Q(price__gte=0), name="course_price_not_negative")]

    def __str__(self):
        return self.title


class Batch(BaseModel):
    course = models.ForeignKey(Course, on_delete=models.PROTECT, related_name="batches")
    branch = models.ForeignKey(Branch, null=True, blank=True, on_delete=models.PROTECT)
    name = models.CharField(max_length=100)
    start_date = models.DateField()
    end_date = models.DateField(null=True, blank=True)
    is_active = models.BooleanField(default=True)

    class Meta:
        constraints = [
            models.UniqueConstraint(fields=["course", "name"], name="unique_batch_name_per_course"),
            models.CheckConstraint(
                condition=models.Q(end_date__isnull=True) | models.Q(end_date__gte=models.F("start_date")),
                name="batch_ends_after_start",
            ),
        ]

    def __str__(self):
        return f"{self.course} / {self.name}"


class StaffAssignment(BaseModel):
    """Which trainer teaches which batch. Ending an assignment keeps the history."""

    staff = models.ForeignKey(StaffProfile, on_delete=models.PROTECT, related_name="assignments")
    batch = models.ForeignKey(Batch, on_delete=models.PROTECT, related_name="staff_assignments")
    ended_on = models.DateField(null=True, blank=True)

    class Meta:
        constraints = [models.UniqueConstraint(
            fields=["staff", "batch"], condition=models.Q(ended_on__isnull=True),
            name="one_open_assignment_per_staff_batch")]


class Enrolment(BaseModel):
    class Status(models.TextChoices):
        ACTIVE = "active"
        COMPLETED = "completed"
        WITHDRAWN = "withdrawn"

    student = models.ForeignKey(StudentProfile, on_delete=models.PROTECT, related_name="enrolments")
    course = models.ForeignKey(Course, on_delete=models.PROTECT, related_name="enrolments")
    batch = models.ForeignKey(Batch, null=True, blank=True, on_delete=models.PROTECT, related_name="enrolments")
    status = models.CharField(max_length=12, choices=Status.choices, default=Status.ACTIVE)
    enrolled_on = models.DateField()

    class Meta:
        constraints = [models.UniqueConstraint(
            fields=["student", "course"], condition=models.Q(status="active"),
            name="one_active_enrolment_per_course")]

    def clean(self):
        from django.core.exceptions import ValidationError

        if self.batch and self.batch.course_id != self.course_id:
            raise ValidationError({"batch": "Batch belongs to a different course."})


class TimetableSlot(BaseModel):
    batch = models.ForeignKey(Batch, on_delete=models.CASCADE, related_name="slots")
    weekday = models.PositiveSmallIntegerField(choices=list(enumerate(
        ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"])))
    starts_at = models.TimeField()
    ends_at = models.TimeField()
    room = models.CharField(max_length=60, blank=True)

    class Meta:
        ordering = ["weekday", "starts_at"]
        constraints = [
            models.UniqueConstraint(fields=["batch", "weekday", "starts_at"], name="unique_slot"),
            models.CheckConstraint(condition=models.Q(ends_at__gt=models.F("starts_at")), name="slot_ends_after_start"),
        ]
