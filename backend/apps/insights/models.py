from django.conf import settings
from django.db import models

from apps.core.models import BaseModel
from apps.people.models import StudentProfile

USER = settings.AUTH_USER_MODEL


class ProgressReport(BaseModel):
    """A summary a trainer reviews before the family can see it."""

    student = models.ForeignKey(StudentProfile, on_delete=models.PROTECT)
    text = models.TextField()
    source = models.CharField(max_length=10, choices=[("rules", "Calculated"), ("ai", "AI draft")])
    facts = models.JSONField(default=dict)
    published_at = models.DateTimeField(null=True, blank=True)
    approved_by = models.ForeignKey(USER, null=True, blank=True, on_delete=models.PROTECT)

    class Meta:
        ordering = ["-created_at"]


class MLModelVersion(BaseModel):
    algorithm = models.CharField(max_length=60)
    metrics = models.JSONField()
    rows = models.PositiveIntegerField()
    file_name = models.CharField(max_length=200, blank=True)
    is_active = models.BooleanField(default=False)


class AIConversation(BaseModel):
    user = models.ForeignKey(USER, on_delete=models.CASCADE)
    title = models.CharField(max_length=100)


class AIMessage(BaseModel):
    conversation = models.ForeignKey(AIConversation, on_delete=models.CASCADE, related_name="messages")
    role = models.CharField(max_length=10, choices=[("user", "User"), ("model", "Assistant")])
    text = models.TextField()

    class Meta:
        ordering = ["created_at"]
