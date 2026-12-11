from rest_framework.views import exception_handler


def handler(exc, context):
    """Every error has the shape {"error": {"status", "detail"}}."""
    response = exception_handler(exc, context)
    if response is not None:
        data = response.data
        detail = data.get("detail", data) if isinstance(data, dict) else data
        response.data = {"error": {"status": response.status_code, "detail": detail}}
    return response
