from .api import Resource, serializer_for
from .models import AuditLog


class AuditLogViewSet(Resource):
    queryset = AuditLog.objects.select_related("actor")
    serializer_class = serializer_for(AuditLog)
    read_codes = ("audit.view",)
    http_method_names = ["get"]
    filter_params = ("object_type",)
