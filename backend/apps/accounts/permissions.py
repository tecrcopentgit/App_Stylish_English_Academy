from rest_framework.permissions import BasePermission


class HasCode(BasePermission):
    """Views declare required_codes = {"list": "students.view", ...}. Unlisted actions are denied."""

    def has_permission(self, request, view):
        if not request.user.is_authenticated:
            return False
        action = getattr(view, "action", None) or request.method.lower()
        code = getattr(view, "required_codes", {}).get(action)
        return bool(code) and request.user.has_code(code)
