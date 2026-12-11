import hashlib

import requests

from apps.core.integrations import ProviderError, config

from .models import Notification, NotificationPreference, WhatsAppMessageLog


def notify(users, category, title, body):
    users = [u for u in users if u and u.is_active]
    muted = {p.user_id for p in NotificationPreference.objects.filter(user__in=users)
             if category in p.muted_categories}
    Notification.objects.bulk_create(
        [Notification(user=u, category=category, title=title, body=body) for u in users if u.pk not in muted])


def notify_family(student, category, title, body):
    parents = [g.parent.user for g in student.guardians.filter(verified_at__isnull=False).select_related("parent__user")]
    notify([student.user, *parents], category, title, body)


def deliver(log):
    """Send one queued WhatsApp template message through the official Cloud API."""
    token, phone_id = config("WHATSAPP_TOKEN", "WHATSAPP_PHONE_NUMBER_ID")
    log.attempts += 1
    body = {"messaging_product": "whatsapp", "to": log.to.lstrip("+"), "type": "template",
            "template": {"name": log.template, "language": {"code": "en"}, "components": [
                {"type": "body", "parameters": [{"type": "text", "text": str(p)} for p in log.parameters]}]}}
    try:
        response = requests.post(f"https://graph.facebook.com/v23.0/{phone_id}/messages", json=body,
                                 headers={"Authorization": f"Bearer {token}"}, timeout=15)
        response.raise_for_status()
        log.provider_id = response.json()["messages"][0]["id"]
        log.status, log.error = "sent", ""
    except (requests.RequestException, KeyError, IndexError, ValueError) as error:
        log.status, log.error = "failed", str(error)[:500]
    log.save()
    return log


def queue_whatsapp(student, number, template, parameters):
    key = hashlib.sha256(f"{student.pk}|{number}|{template}|{parameters}".encode()).hexdigest()
    return WhatsAppMessageLog.objects.get_or_create(dedupe_key=key, defaults={
        "student": student, "to": number, "template": template, "parameters": parameters})
