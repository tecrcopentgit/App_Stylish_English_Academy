import hashlib
import hmac
from urllib.parse import quote

from django.db import transaction
from django.http import HttpResponse
from django.utils import timezone
from rest_framework.decorators import action
from rest_framework.exceptions import PermissionDenied, ValidationError
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.accounts.models import User
from apps.core.api import Resource, serializer_for
from apps.core.integrations import config
from apps.people.access import visible_students

from .models import CATEGORIES, Announcement, Notification, NotificationPreference, WhatsAppMessageLog
from .services import deliver, notify, queue_whatsapp


class AnnouncementViewSet(Resource):
    queryset = Announcement.objects.select_related("created_by")
    serializer_class = serializer_for(Announcement, read_only=["created_by"])
    write_codes = ("notifications.send",)
    http_method_names = ["get", "post"]

    def scope(self, queryset):
        user = self.request.user
        if user.has_code("notifications.send"):
            return queryset
        group = {"student": "students", "parent": "parents"}.get(user.role_slug, "staff")
        return queryset.filter(audience__in=["everyone", group])

    @transaction.atomic
    def perform_create(self, serializer):
        item = serializer.save(created_by=self.request.user)
        users = User.objects.filter(is_active=True)
        if item.audience in ("students", "parents"):
            users = users.filter(role__slug=item.audience[:-1])
        elif item.audience == "staff":
            users = users.exclude(role__slug__in=["student", "parent"])
        notify(list(users), "announcement", item.title, item.body)


class NotificationViewSet(Resource):
    queryset = Notification.objects.all()
    serializer_class = serializer_for(Notification, ["id", "category", "title", "body", "read_at", "created_at"])
    http_method_names = ["get", "post"]

    def scope(self, queryset):
        return queryset.filter(user=self.request.user)

    def create(self, request, *args, **kwargs):
        raise PermissionDenied()

    @action(detail=True, methods=["post"])
    def read(self, request, pk=None):
        item = self.get_object()
        item.read_at = item.read_at or timezone.now()
        item.save()
        return Response({"read_at": item.read_at})


class PreferenceView(APIView):
    def get(self, request):
        pref, _ = NotificationPreference.objects.get_or_create(user=request.user)
        return Response({"muted_categories": pref.muted_categories, "available": [c for c, _ in CATEGORIES]})

    def post(self, request):
        wanted = request.data.get("muted_categories")
        if not isinstance(wanted, list) or not set(wanted) <= {c for c, _ in CATEGORIES}:
            raise ValidationError("Unknown category.")
        NotificationPreference.objects.update_or_create(user=request.user, defaults={"muted_categories": wanted})
        return Response({"muted_categories": wanted})


class WhatsAppViewSet(Resource):
    queryset = WhatsAppMessageLog.objects.select_related("student")
    serializer_class = serializer_for(WhatsAppMessageLog)
    read_codes = ("notifications.send",)
    filter_params = ("status", "student")
    http_method_names = ["get", "post"]

    def initial(self, request, *args, **kwargs):
        super().initial(request, *args, **kwargs)
        if not request.user.has_code("notifications.send"):
            raise PermissionDenied()

    def create(self, request, *args, **kwargs):
        raise PermissionDenied("Use send.")

    @action(detail=False, methods=["post"])
    def send(self, request):
        """Send an approved template to every verified, opted-in guardian of a student."""
        student = visible_students(request.user).filter(student_code=request.data.get("student_code")).first()
        template = str(request.data.get("template", "")).strip()
        parameters = request.data.get("parameters", [])
        if isinstance(parameters, str):
            parameters = [p.strip() for p in parameters.split("|") if p.strip()]
        if not isinstance(parameters, list):
            raise ValidationError({"parameters": "Send a list, or text separated by |."})
        if not student or not template:
            raise ValidationError("Give a valid student ID and template name.")
        guardians = student.guardians.filter(verified_at__isnull=False, parent__whatsapp_opt_in_at__isnull=False) \
            .exclude(parent__whatsapp_number="").select_related("parent")
        if not guardians:
            raise ValidationError("No verified guardian has opted in to WhatsApp.")
        results = []
        for guardian in guardians:
            number = guardian.parent.whatsapp_number
            log, created = queue_whatsapp(student, number, template, parameters)
            manual = f"https://wa.me/{number.lstrip('+')}?text={quote(' '.join(map(str, parameters)))}"
            if created or log.status == "failed":
                try:
                    deliver(log)
                except Exception as error:  # keep the log so it can be retried
                    log.status, log.error = "failed", str(error)[:500]
                    log.save()
            results.append({"status": log.status, "duplicate": not created, "error": log.error, "manual_link": manual})
        return Response(results)

    @action(detail=True, methods=["post"])
    def retry(self, request, pk=None):
        log = self.get_object()
        if log.status != "failed" or log.attempts >= 5:
            raise ValidationError("Only failed messages with attempts left can be retried.")
        return Response({"status": deliver(log).status})


class WhatsAppWebhook(APIView):
    authentication_classes = []
    permission_classes = [AllowAny]
    throttle_classes = []

    def get(self, request):
        (token,) = config("WHATSAPP_VERIFY_TOKEN")
        if request.query_params.get("hub.verify_token") != token:
            raise PermissionDenied()
        return HttpResponse(request.query_params.get("hub.challenge", ""), content_type="text/plain")

    def post(self, request):
        (secret,) = config("WHATSAPP_APP_SECRET")
        expected = "sha256=" + hmac.new(secret.encode(), request.body, hashlib.sha256).hexdigest()
        if not hmac.compare_digest(expected.encode(), request.headers.get("X-Hub-Signature-256", "").encode()):
            raise PermissionDenied("Bad signature.")
        for entry in request.data.get("entry", []):
            for change in entry.get("changes", []):
                for status in change.get("value", {}).get("statuses", []):
                    WhatsAppMessageLog.objects.filter(provider_id=status.get("id")).exclude(status="read") \
                        .update(status=str(status.get("status", ""))[:12])
        return Response({"ok": True})
