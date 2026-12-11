from django.contrib import admin
from django.contrib.auth.admin import UserAdmin

from .models import LoginHistory, Role, User


@admin.register(User)
class AccountAdmin(UserAdmin):
    ordering = ["full_name"]
    list_display = ["full_name", "email", "phone", "role", "is_active"]
    search_fields = ["full_name", "email", "phone"]
    list_filter = ["role", "is_active"]
    fieldsets = [
        (None, {"fields": ["email", "phone", "password"]}),
        ("Profile", {"fields": ["full_name", "role"]}),
        ("Access", {"fields": ["is_active", "is_staff", "is_superuser"]}),
    ]
    add_fieldsets = [(None, {"fields": ["email", "phone", "full_name", "role", "password1", "password2"]})]


@admin.register(Role)
class RoleAdmin(admin.ModelAdmin):
    filter_horizontal = ["permissions"]


@admin.register(LoginHistory)
class LoginHistoryAdmin(admin.ModelAdmin):
    list_display = ["identifier", "success", "ip_address", "created_at"]

    def has_add_permission(self, request):
        return False

    def has_change_permission(self, request, obj=None):
        return False
