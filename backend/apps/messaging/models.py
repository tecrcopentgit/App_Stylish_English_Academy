from django.conf import settings
from django.db import models

from apps.core.models import BaseModel
from apps.people.models import StudentProfile

USER = settings.AUTH_USER_MODEL
CATEGORIES = [(c, c.title()) for c in (
    "announcement", "academic", "attendance", "fees", "payments", "courses", "assignments", "examinations", "tasks")]


class Announcement(BaseModel):
    AUDIENCES = [(a, a.title()) for a in ("everyone", "students", "parents", "staff")]
    title = models.CharField(max_length=160)
    body = models.TextField()
    audience = models.CharField(max_length=10, choices=AUDIENCES, default="everyone")
    created_by = models.ForeignKey(USER, on_delete=models.PROTECT)


class Notification(BaseModel):
    user = models.ForeignKey(USER, on_delete=models.CASCADE, related_name="notifications")
    category = models.CharField(max_length=20, choices=CATEGORIES)
    title = models.CharField(max_length=160)
    body = models.TextField()
    read_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ["-created_at"]


class NotificationPreference(models.Model):
    user = models.OneToOneField(USER, on_delete=models.CASCADE)
    muted_categories = models.JSONField(default=list, blank=True)


class WhatsAppMessageLog(BaseModel):
    student = models.ForeignKey(StudentProfile, on_delete=models.PROTECT)
    to = models.CharField(max_length=16)
    template = models.CharField(max_length=100)
    parameters = models.JSONField(default=list)
    status = models.CharField(max_length=12, default="queued")
    provider_id = models.CharField(max_length=120, blank=True, db_index=True)
    error = models.CharField(max_length=500, blank=True)
    attempts = models.PositiveSmallIntegerField(default=0)
    dedupe_key = models.CharField(max_length=64, unique=True)

    class Meta:
        ordering = ["-created_at"]
