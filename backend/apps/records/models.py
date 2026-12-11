from django.conf import settings
from django.core.validators import MaxValueValidator, MinValueValidator
from django.db import models

from apps.academics.models import Batch
from apps.core.models import BaseModel
from apps.people.models import StaffProfile, StudentProfile

USER = settings.AUTH_USER_MODEL
SKILLS = [(s, s.replace("_", " ").title()) for s in (
    "grammar", "vocabulary", "reading", "writing", "listening", "speaking",
    "pronunciation", "communication", "confidence", "examination")]
ATTENDANCE = [(s, s.title()) for s in ("present", "absent", "late", "leave")]
STATES = [(s, s.title()) for s in ("pending", "approved", "rejected")]


class ClassSession(BaseModel):
    batch = models.ForeignKey(Batch, on_delete=models.PROTECT, related_name="sessions")
    date = models.DateField()
    topic = models.CharField(max_length=200)
    activities = models.TextField(blank=True)
    homework = models.TextField(blank=True)
    trainer = models.ForeignKey(USER, null=True, on_delete=models.SET_NULL)

    class Meta:
        ordering = ["-date", "-created_at"]
        constraints = [models.UniqueConstraint(fields=["batch", "date", "topic"], name="unique_session")]

    def __str__(self):
        return f"{self.date} {self.batch.name}: {self.topic}"


class Attendance(BaseModel):
    session = models.ForeignKey(ClassSession, on_delete=models.PROTECT, related_name="attendance")
    student = models.ForeignKey(StudentProfile, on_delete=models.PROTECT)
    status = models.CharField(max_length=10, choices=ATTENDANCE)

    class Meta:
        constraints = [models.UniqueConstraint(fields=["session", "student"], name="one_attendance_per_class")]

    def __str__(self):
        return f"{self.student} / {self.session} / {self.status}"


class AttendanceCorrection(BaseModel):
    attendance = models.ForeignKey(Attendance, on_delete=models.PROTECT)
    requested_status = models.CharField(max_length=10, choices=ATTENDANCE)
    previous_status = models.CharField(max_length=10, choices=ATTENDANCE, blank=True)
    reason = models.CharField(max_length=300)
    state = models.CharField(max_length=10, choices=STATES, default="pending")
    requested_by = models.ForeignKey(USER, on_delete=models.PROTECT, related_name="+")
    decided_by = models.ForeignKey(USER, null=True, blank=True, on_delete=models.PROTECT, related_name="+")


class DailyActivity(BaseModel):
    session = models.ForeignKey(ClassSession, on_delete=models.PROTECT, related_name="activity_rows")
    student = models.ForeignKey(StudentProfile, on_delete=models.PROTECT)
    homework_done = models.BooleanField(default=False)
    participation = models.PositiveSmallIntegerField(validators=[MinValueValidator(1), MaxValueValidator(5)])
    remarks = models.CharField(max_length=500, blank=True)

    class Meta:
        constraints = [
            models.UniqueConstraint(fields=["session", "student"], name="one_activity_per_class"),
            models.CheckConstraint(condition=models.Q(participation__gte=1, participation__lte=5), name="participation_1_to_5"),
        ]


class Assessment(BaseModel):
    batch = models.ForeignKey(Batch, on_delete=models.PROTECT)
    title = models.CharField(max_length=160)
    skill = models.CharField(max_length=20, choices=SKILLS)
    date = models.DateField()
    max_marks = models.DecimalField(max_digits=6, decimal_places=2, validators=[MinValueValidator(1)])

    class Meta:
        ordering = ["-date", "-created_at"]
        constraints = [models.CheckConstraint(condition=models.Q(max_marks__gt=0), name="max_marks_positive")]

    def __str__(self):
        return f"{self.title} ({self.skill}, {self.date})"


class AssessmentResult(BaseModel):
    assessment = models.ForeignKey(Assessment, on_delete=models.PROTECT, related_name="results")
    student = models.ForeignKey(StudentProfile, on_delete=models.PROTECT)
    marks = models.DecimalField(max_digits=6, decimal_places=2, validators=[MinValueValidator(0)])
    remarks = models.CharField(max_length=500, blank=True)

    class Meta:
        constraints = [
            models.UniqueConstraint(fields=["assessment", "student"], name="one_result_per_assessment"),
            models.CheckConstraint(condition=models.Q(marks__gte=0), name="marks_not_negative"),
        ]


class ResultRevision(models.Model):
    """Earlier marks are kept whenever a result is changed."""

    result = models.ForeignKey(AssessmentResult, on_delete=models.PROTECT, related_name="revisions")
    marks = models.DecimalField(max_digits=6, decimal_places=2)
    remarks = models.CharField(max_length=500, blank=True)
    changed_by = models.ForeignKey(USER, on_delete=models.PROTECT)
    created_at = models.DateTimeField(auto_now_add=True)


class StaffAttendance(BaseModel):
    staff = models.ForeignKey(StaffProfile, on_delete=models.PROTECT)
    date = models.DateField()
    check_in = models.DateTimeField()
    check_out = models.DateTimeField(null=True, blank=True)
    is_late = models.BooleanField(default=False)

    class Meta:
        ordering = ["-date"]
        constraints = [models.UniqueConstraint(fields=["staff", "date"], name="one_staff_day")]


class LeaveRequest(BaseModel):
    staff = models.ForeignKey(StaffProfile, on_delete=models.PROTECT)
    start_date = models.DateField()
    end_date = models.DateField()
    reason = models.CharField(max_length=300)
    state = models.CharField(max_length=10, choices=STATES, default="pending")
    decided_by = models.ForeignKey(USER, null=True, blank=True, on_delete=models.PROTECT)

    class Meta:
        constraints = [models.CheckConstraint(condition=models.Q(end_date__gte=models.F("start_date")), name="leave_dates")]


class StaffTask(BaseModel):
    staff = models.ForeignKey(StaffProfile, on_delete=models.CASCADE)
    title = models.CharField(max_length=200)
    due_date = models.DateField(null=True, blank=True)
    done = models.BooleanField(default=False)


class StaffEvaluation(BaseModel):
    staff = models.ForeignKey(StaffProfile, on_delete=models.PROTECT)
    month = models.DateField(help_text="First day of the month")
    score = models.PositiveSmallIntegerField(validators=[MinValueValidator(1), MaxValueValidator(10)])
    remarks = models.TextField(blank=True)
    approved_by = models.ForeignKey(USER, null=True, blank=True, on_delete=models.PROTECT)

    class Meta:
        constraints = [models.UniqueConstraint(fields=["staff", "month"], name="one_evaluation_per_month")]


class DayAttendance(BaseModel):
    """One presence mark per student per day, set by admin or by the staff member who looks after the student."""

    student = models.ForeignKey(StudentProfile, on_delete=models.PROTECT, related_name="day_attendance")
    date = models.DateField(db_index=True)
    status = models.CharField(max_length=10, choices=ATTENDANCE)
    note = models.CharField(max_length=200, blank=True)
    marked_by = models.ForeignKey(USER, null=True, on_delete=models.SET_NULL, related_name="+")

    class Meta:
        constraints = [models.UniqueConstraint(fields=["student", "date"], name="one_day_mark_per_student")]
        ordering = ["-date", "student__full_name"]


class PerformanceRecord(BaseModel):
    """One result or score for a student: a test, a school exam, a talent, a skill or anything else the staff track."""

    class Kind(models.TextChoices):
        TEST = "test", "Test"
        SCHOOL_EXAM = "school_exam", "School exam"
        TALENT = "talent", "Talent"
        SKILL = "skill", "Skill"
        OTHER = "other", "Other"

    student = models.ForeignKey(StudentProfile, on_delete=models.PROTECT, related_name="performance_records")
    kind = models.CharField(max_length=12, choices=Kind.choices, db_index=True)
    subject = models.CharField(max_length=80, blank=True, help_text="Subject, talent or skill, for example Maths or Singing")
    title = models.CharField(max_length=160)
    score = models.DecimalField(max_digits=7, decimal_places=2, validators=[MinValueValidator(0)])
    max_score = models.DecimalField(max_digits=7, decimal_places=2, default=100, validators=[MinValueValidator(1)])
    date = models.DateField(db_index=True)
    remarks = models.CharField(max_length=500, blank=True)
    recorded_by = models.ForeignKey(USER, null=True, on_delete=models.SET_NULL, related_name="+")

    class Meta:
        ordering = ["-date", "-created_at"]
        constraints = [
            models.CheckConstraint(condition=models.Q(score__gte=0), name="perf_score_not_negative"),
            models.CheckConstraint(condition=models.Q(max_score__gt=0), name="perf_max_positive"),
        ]

    @property
    def percent(self):
        return round(float(self.score) * 100 / float(self.max_score), 1)
