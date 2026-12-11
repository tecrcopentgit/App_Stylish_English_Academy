from django.conf import settings
from rest_framework.exceptions import APIException


class NotConfigured(APIException):
    status_code = 503
    default_detail = "This integration is not set up yet. Add its keys to the server environment."


class ProviderError(APIException):
    status_code = 502
    default_detail = "The external service could not complete the request."


def config(*names):
    values = [settings.INTEGRATIONS.get(n) for n in names]
    if not all(values):
        raise NotConfigured(f"Not set up: add {', '.join(names)} to the server environment.")
    return values
