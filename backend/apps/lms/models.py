import secrets

from django.db import models

from apps.academics.models import Course
from apps.core.models import BaseModel
from apps.people.models import StudentProfile


class CourseModule(BaseModel):
    course = models.ForeignKey(Course, on_delete=models.CASCADE, related_name="modules")
    title = models.CharField(max_length=160)
    position = models.PositiveSmallIntegerField(default=1)

    class Meta:
        ordering = ["course", "position", "created_at"]

    def __str__(self):
        return f"{self.course} / {self.title}"


class Lesson(BaseModel):
    module = models.ForeignKey(CourseModule, on_delete=models.CASCADE, related_name="lessons")
    title = models.CharField(max_length=160)
    position = models.PositiveSmallIntegerField(default=1)
    content = models.TextField(blank=True)
    video_uid = models.CharField(max_length=64, blank=True, help_text="Cloudflare Stream video id")
    resource_url = models.URLField(blank=True, help_text="PDF or other material")

    class Meta:
        ordering = ["module__position", "position", "created_at"]

    def __str__(self):
        return self.title


class LessonProgress(BaseModel):
    student = models.ForeignKey(StudentProfile, on_delete=models.CASCADE)
    lesson = models.ForeignKey(Lesson, on_delete=models.CASCADE)
    position_seconds = models.PositiveIntegerField(default=0)
    completed = models.BooleanField(default=False)

    class Meta:
        constraints = [models.UniqueConstraint(fields=["student", "lesson"], name="one_progress_per_lesson")]


class Quiz(BaseModel):
    course = models.ForeignKey(Course, on_delete=models.CASCADE, related_name="quizzes")
    title = models.CharField(max_length=160)
    time_limit_minutes = models.PositiveSmallIntegerField(default=10)
    pass_percent = models.PositiveSmallIntegerField(default=50)
    max_attempts = models.PositiveSmallIntegerField(default=3)

    def __str__(self):
        return self.title


class Question(BaseModel):
    KINDS = [("mcq", "Multiple choice"), ("true_false", "True or false"), ("short", "Short answer")]
    quiz = models.ForeignKey(Quiz, on_delete=models.CASCADE, related_name="questions")
    kind = models.CharField(max_length=12, choices=KINDS)
    text = models.TextField()
    options = models.JSONField(default=list, blank=True)
    answer = models.CharField(max_length=300, help_text="For short answers separate accepted answers with |")
    marks = models.PositiveSmallIntegerField(default=1)

    class Meta:
        ordering = ["created_at"]


class QuizAttempt(BaseModel):
    quiz = models.ForeignKey(Quiz, on_delete=models.PROTECT)
    student = models.ForeignKey(StudentProfile, on_delete=models.PROTECT)
    submitted_at = models.DateTimeField(null=True, blank=True)
    answers = models.JSONField(default=dict, blank=True)
    score = models.PositiveSmallIntegerField(null=True, blank=True)
    total = models.PositiveSmallIntegerField(null=True, blank=True)


class Assignment(BaseModel):
    course = models.ForeignKey(Course, on_delete=models.CASCADE, related_name="assignments")
    title = models.CharField(max_length=160)
    instructions = models.TextField()
    due_date = models.DateField(null=True, blank=True)

    def __str__(self):
        return self.title


class AssignmentSubmission(BaseModel):
    assignment = models.ForeignKey(Assignment, on_delete=models.PROTECT)
    student = models.ForeignKey(StudentProfile, on_delete=models.PROTECT)
    answer = models.TextField()
    marks = models.PositiveSmallIntegerField(null=True, blank=True)
    feedback = models.CharField(max_length=500, blank=True)

    class Meta:
        constraints = [models.UniqueConstraint(fields=["assignment", "student"], name="one_submission")]


def certificate_code():
    return "SEA-" + secrets.token_hex(6).upper()


class Certificate(BaseModel):
    student = models.ForeignKey(StudentProfile, on_delete=models.PROTECT)
    course = models.ForeignKey(Course, on_delete=models.PROTECT)
    code = models.CharField(max_length=20, unique=True, default=certificate_code, editable=False)

    class Meta:
        constraints = [models.UniqueConstraint(fields=["student", "course"], name="one_certificate_per_course")]
