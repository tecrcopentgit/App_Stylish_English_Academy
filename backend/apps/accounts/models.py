import re

from django.contrib.auth.models import AbstractBaseUser, BaseUserManager, PermissionsMixin
from django.db import models
from django.db.models.functions import Lower

from apps.core.models import BaseModel


def normalise_phone(value):
    """Store Indian 10-digit numbers as +91XXXXXXXXXX."""
    if not value:
        return None
    digits = re.sub(r"[^\d+]", "", value)
    if re.fullmatch(r"\d{10}", digits):
        digits = "+91" + digits
    return digits or None


class Permission(models.Model):
    code = models.CharField(max_length=60, unique=True)
    description = models.CharField(max_length=200)

    def __str__(self):
        return self.code


class Role(BaseModel):
    slug = models.SlugField(max_length=50, unique=True)
    name = models.CharField(max_length=80)
    is_system = models.BooleanField(default=False)
    permissions = models.ManyToManyField(Permission, blank=True)

    def __str__(self):
        return self.name


class UserManager(BaseUserManager):
    def create_user(self, email=None, password=None, phone=None, **extra):
        if not email and not phone:
            raise ValueError("An email address or phone number is required")
        user = self.model(email=email, phone=phone, **extra)
        user.set_password(password)  # None gives an unusable password
        user.save(using=self._db)
        return user

    def create_superuser(self, email, password, **extra):
        extra.update(is_staff=True, is_superuser=True)
        extra.setdefault("role", Role.objects.filter(slug="super_admin").first())
        return self.create_user(email=email, password=password, **extra)


class User(BaseModel, AbstractBaseUser, PermissionsMixin):
    email = models.EmailField(null=True, blank=True, unique=True)
    phone = models.CharField(max_length=16, null=True, blank=True, unique=True)
    full_name = models.CharField(max_length=150)
    role = models.ForeignKey(Role, null=True, blank=True, on_delete=models.PROTECT)
    is_active = models.BooleanField(default=True)
    is_staff = models.BooleanField(default=False, help_text="Can open the Django admin")
    must_change_password = models.BooleanField(default=False, help_text="Set for starter passwords: only changing it is allowed")

    objects = UserManager()
    USERNAME_FIELD = "email"
    REQUIRED_FIELDS = ["full_name"]

    class Meta:
        constraints = [
            models.UniqueConstraint(Lower("email"), name="user_email_ci_unique"),
            models.CheckConstraint(
                condition=models.Q(email__isnull=False) | models.Q(phone__isnull=False),
                name="user_has_email_or_phone",
            ),
        ]

    def save(self, *args, **kwargs):
        self.email = self.email.strip().lower() if self.email else None
        self.phone = normalise_phone(self.phone)
        super().save(*args, **kwargs)

    @property
    def role_slug(self):
        return self.role.slug if self.role else None

    def __str__(self):
        return self.full_name

    def permission_codes(self):
        if not hasattr(self, "_codes"):
            self._codes = self._load_codes()
        return self._codes

    def _load_codes(self):
        if self.is_superuser or self.role_slug == "super_admin":
            return set(Permission.objects.values_list("code", flat=True))
        if not self.role:
            return set()
        return set(self.role.permissions.values_list("code", flat=True))

    def has_code(self, code):
        return self.is_active and code in self.permission_codes()


class LoginHistory(models.Model):
    user = models.ForeignKey(User, null=True, on_delete=models.CASCADE)
    identifier = models.CharField(max_length=254)
    success = models.BooleanField()
    ip_address = models.GenericIPAddressField(null=True)
    user_agent = models.CharField(max_length=300, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-created_at"]
        indexes = [models.Index(fields=["user", "-created_at"])]
