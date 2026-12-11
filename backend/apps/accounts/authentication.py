from rest_framework.exceptions import PermissionDenied
from rest_framework_simplejwt.authentication import JWTAuthentication

# Someone on a starter password may only see who they are, change the password, or sign out.
ALLOWED = ("/api/v1/auth/me/", "/api/v1/auth/logout/", "/api/v1/accounts/change-password/")


class StarterPasswordJWT(JWTAuthentication):
    def authenticate(self, request):
        result = super().authenticate(request)
        if result and result[0].must_change_password and request.path not in ALLOWED:
            raise PermissionDenied("Change your starter password to continue.")
        return result
