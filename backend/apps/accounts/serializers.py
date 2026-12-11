from django.contrib.auth.password_validation import validate_password
from django.contrib.auth.tokens import default_token_generator
from django.core.exceptions import ValidationError as DjangoValidationError
from django.utils.http import urlsafe_base64_decode
from rest_framework import serializers

from .models import User


class LoginSerializer(serializers.Serializer):
    identifier = serializers.CharField(max_length=254, help_text="Email or phone number")
    password = serializers.CharField(max_length=128, trim_whitespace=False)


class RefreshSerializer(serializers.Serializer):
    refresh = serializers.CharField()


class ForgotPasswordSerializer(serializers.Serializer):
    email = serializers.EmailField()


class ResetPasswordSerializer(serializers.Serializer):
    uid = serializers.CharField()
    token = serializers.CharField()
    password = serializers.CharField(max_length=128, trim_whitespace=False)

    def validate(self, data):
        try:
            pk = urlsafe_base64_decode(data["uid"]).decode()
            user = User.objects.get(pk=pk, is_active=True)
        except (ValueError, DjangoValidationError, User.DoesNotExist):
            user = None
        if not user or not default_token_generator.check_token(user, data["token"]):
            raise serializers.ValidationError("This reset link is invalid or has expired.")
        try:
            validate_password(data["password"], user)
        except DjangoValidationError as error:
            raise serializers.ValidationError({"password": error.messages})
        data["user"] = user
        return data


class MeSerializer(serializers.ModelSerializer):
    role = serializers.CharField(source="role_slug", allow_null=True)
    role_name = serializers.CharField(source="role.name", default=None)
    permissions = serializers.SerializerMethodField()

    class Meta:
        model = User
        fields = ["id", "full_name", "email", "phone", "role", "role_name", "permissions", "must_change_password"]

    def get_permissions(self, user) -> list[str]:
        return sorted(user.permission_codes())
