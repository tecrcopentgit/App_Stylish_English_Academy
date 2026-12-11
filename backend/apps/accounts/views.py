from django.conf import settings
from django.contrib.auth.tokens import default_token_generator
from django.core.mail import send_mail
from django.db import transaction
from django.utils import timezone
from django.utils.encoding import force_bytes
from django.utils.http import urlsafe_base64_encode
from drf_spectacular.utils import extend_schema
from rest_framework import status
from rest_framework.exceptions import AuthenticationFailed
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.views import APIView
from rest_framework_simplejwt.exceptions import TokenError
from rest_framework_simplejwt.tokens import RefreshToken
from rest_framework_simplejwt.views import TokenRefreshView

from .models import LoginHistory, User, normalise_phone
from .serializers import (ForgotPasswordSerializer, LoginSerializer, MeSerializer,
                          RefreshSerializer, ResetPasswordSerializer)


class PublicAuthView(APIView):
    authentication_classes = []
    permission_classes = [AllowAny]
    throttle_scope = "auth"


class LoginView(PublicAuthView):
    @extend_schema(request=LoginSerializer, responses=dict)
    def post(self, request):
        data = LoginSerializer(data=request.data)
        data.is_valid(raise_exception=True)
        identifier = data.validated_data["identifier"].strip()
        password = data.validated_data["password"]
        if "@" in identifier:
            user = User.objects.filter(email=identifier.lower()).first()
        else:
            phone = normalise_phone(identifier)
            user = User.objects.filter(phone=phone).first() if phone else None
        if user:
            ok = user.check_password(password) and user.is_active
        else:
            User().set_password(password)  # similar timing for unknown accounts
            ok = False
        LoginHistory.objects.create(
            user=user, identifier=identifier, success=ok,
            ip_address=request.META.get("REMOTE_ADDR"),
            user_agent=request.META.get("HTTP_USER_AGENT", "")[:300],
        )
        if not ok:
            raise AuthenticationFailed("Incorrect login details or inactive account.")
        user.last_login = timezone.now()
        user.save(update_fields=["last_login"])
        refresh = RefreshToken.for_user(user)
        return Response({"access": str(refresh.access_token), "refresh": str(refresh),
                         "user": MeSerializer(user).data})

    def get_authenticate_header(self, request):
        return "Bearer"


class RefreshView(TokenRefreshView):
    throttle_scope = "auth_refresh"


class LogoutView(APIView):
    @extend_schema(request=RefreshSerializer, responses={204: None})
    def post(self, request):
        data = RefreshSerializer(data=request.data)
        data.is_valid(raise_exception=True)
        try:
            token = RefreshToken(data.validated_data["refresh"])
            if str(token["user_id"]) != str(request.user.pk):
                raise TokenError("Not your token")
            token.blacklist()
        except TokenError:
            return Response({"error": {"status": 400, "detail": "Invalid refresh token."}},
                            status=status.HTTP_400_BAD_REQUEST)
        return Response(status=status.HTTP_204_NO_CONTENT)


class MeView(APIView):
    @extend_schema(responses=MeSerializer)
    def get(self, request):
        return Response(MeSerializer(request.user).data)


class ForgotPasswordView(PublicAuthView):
    @extend_schema(request=ForgotPasswordSerializer, responses=dict)
    def post(self, request):
        data = ForgotPasswordSerializer(data=request.data)
        data.is_valid(raise_exception=True)
        user = User.objects.filter(email=data.validated_data["email"].lower(), is_active=True).first()
        if user and user.has_usable_password():
            link = (f"{settings.FRONTEND_RESET_URL}?uid={urlsafe_base64_encode(force_bytes(user.pk))}"
                    f"&token={default_token_generator.make_token(user)}")
            send_mail("Reset your password", f"Use this link within one hour:\n{link}",
                      None, [user.email])
        # Same answer either way, so accounts cannot be discovered.
        return Response({"detail": "If that account exists, a reset link has been sent."})


class ResetPasswordView(PublicAuthView):
    @extend_schema(request=ResetPasswordSerializer, responses=dict)
    @transaction.atomic
    def post(self, request):
        data = ResetPasswordSerializer(data=request.data)
        data.is_valid(raise_exception=True)
        user = data.validated_data["user"]
        user.set_password(data.validated_data["password"])
        user.save()
        return Response({"detail": "Password updated."})
