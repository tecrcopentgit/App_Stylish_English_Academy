from .models import AuditLog


def record(actor, action, obj):
    AuditLog.objects.create(
        actor=actor, action=action, object_type=obj._meta.label, object_id=str(obj.pk)
    )
