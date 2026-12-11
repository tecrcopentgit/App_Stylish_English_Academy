from datetime import date

from rest_framework import serializers

from .models import StudentProfile


def age_of(born):
    if not born:
        return None
    today = date.today()
    return today.year - born.year - ((today.month, today.day) < (born.month, born.day))


class GuardianMixin(serializers.Serializer):
    age = serializers.SerializerMethodField()
    login = serializers.SerializerMethodField()
    assigned_staff_name = serializers.SerializerMethodField()
    guardians = serializers.SerializerMethodField()

    def get_age(self, obj):
        return age_of(obj.date_of_birth)

    def get_assigned_staff_name(self, obj):
        return obj.assigned_staff.user.full_name if obj.assigned_staff_id else None

    def get_login(self, obj):
        """The sign-in name of the student's own account, or None if they have no account yet."""
        user = obj.user
        return (user.email or user.phone) if user else None

    def get_guardians(self, obj):
        return [{"name": g.parent.user.full_name, "relation": g.relation, "phone": g.parent.user.phone,
                 "email": g.parent.user.email, "verified": bool(g.verified_at)}
                for g in obj.guardians.select_related("parent__user")]


class StudentSerializer(GuardianMixin, serializers.ModelSerializer):
    class Meta:
        model = StudentProfile
        fields = ["id", "student_code", "full_name", "date_of_birth", "age", "phone", "email", "address",
                  "standard", "gender", "school", "photo", "guardians", "login", "admission_date", "status", "assigned_staff", "assigned_staff_name"]
        read_only_fields = ["photo", "assigned_staff"]


class StudentSummarySerializer(GuardianMixin, serializers.ModelSerializer):
    """For trainers: no address, own phone or date of birth. They do see the guardian's contact."""

    class Meta:
        model = StudentProfile
        fields = ["id", "student_code", "full_name", "age", "standard", "gender", "school", "photo", "guardians", "login",
                  "admission_date", "status", "assigned_staff", "assigned_staff_name"]

    def to_representation(self, obj):
        data = super().to_representation(obj)
        request = self.context.get("request")
        if request and obj.assigned_staff_id and obj.assigned_staff.user_id == request.user.pk:
            # the staff member who looks after this student sees the full contact details
            data.update({"date_of_birth": obj.date_of_birth, "phone": obj.phone, "email": obj.email,
                         "address": obj.address})
        return data
