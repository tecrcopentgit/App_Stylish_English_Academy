from django.contrib.auth.password_validation import validate_password
from django.core.exceptions import ValidationError as DjangoValidationError
from django.db import IntegrityError, transaction
from django.utils import timezone
from rest_framework import serializers
from rest_framework.decorators import action
from rest_framework.exceptions import PermissionDenied, ValidationError
from rest_framework.parsers import MultiPartParser
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.accounts.models import Permission, Role, User, normalise_phone
from apps.core import audit
from apps.core.api import LabelSerializer, Resource, has_any, serializer_for

from .models import AccessRequest, Department, Enquiry, ParentProfile, StaffProfile, StudentGuardian

FAMILY_ROLES = ("student", "parent")


def require_can_grant(actor, role):
    """Nobody may hand out, or act on, more access than they hold themselves."""
    if actor.is_superuser or actor.role_slug == "super_admin" or role is None:
        return
    if role.slug == "admin":
        raise PermissionDenied("Only the main administrator can add or manage co-admins.")
    codes = set(role.permissions.values_list("code", flat=True))
    if role.slug == "super_admin" or not codes <= actor.permission_codes():
        raise PermissionDenied("That role has more access than yours.")


def create_account(*, full_name, role, password, email=None, phone=None):
    phone = normalise_phone(phone)
    email = (email or "").strip().lower() or None
    if not email and not phone:
        raise ValidationError("Give an email address or a phone number.")
    if (email and User.objects.filter(email=email).exists()) or (phone and User.objects.filter(phone=phone).exists()):
        raise ValidationError("An account with that email or phone already exists.")
    try:
        validate_password(password, User(email=email, full_name=full_name))
    except DjangoValidationError as error:
        raise ValidationError({"password": error.messages})
    return User.objects.create_user(email=email, phone=phone, password=password, full_name=full_name, role=role)


class AccountFields(serializers.Serializer):
    full_name = serializers.CharField(max_length=150)
    email = serializers.EmailField(required=False, allow_blank=True)
    phone = serializers.CharField(max_length=16, required=False, allow_blank=True)
    password = serializers.CharField(max_length=128, trim_whitespace=False)


def save_photo(profile, upload):
    if not upload:
        raise ValidationError({"photo": "Choose a picture."})
    if upload.size > 2 * 1024 * 1024:
        raise ValidationError({"photo": "The picture must be under 2 MB."})
    from PIL import Image

    try:
        image = Image.open(upload)
        kind = image.format
        image.verify()
    except Exception:
        raise ValidationError({"photo": "That file is not a picture."})
    if kind not in ("JPEG", "PNG"):
        raise ValidationError({"photo": "Use a JPEG or PNG picture."})
    upload.seek(0)
    upload.name = f"{profile.pk}.{'jpg' if kind == 'JPEG' else 'png'}"
    profile.photo.save(upload.name, upload, save=True)


class StaffCreateSerializer(AccountFields):
    role = serializers.SlugRelatedField(slug_field="slug", queryset=Role.objects.exclude(slug__in=FAMILY_ROLES))
    staff_code = serializers.CharField(max_length=20)
    joining_date = serializers.DateField()
    designation = serializers.CharField(max_length=100, required=False, allow_blank=True)
    qualification = serializers.CharField(max_length=200, required=False, allow_blank=True)
    department = serializers.PrimaryKeyRelatedField(queryset=Department.objects.all(), required=False)
    date_of_birth = serializers.DateField(required=False)
    experience_years = serializers.DecimalField(max_digits=4, decimal_places=1, required=False)
    monthly_salary = serializers.DecimalField(max_digits=10, decimal_places=2, required=False, min_value=0)
    address = serializers.CharField(required=False, allow_blank=True)
    emergency_contact = serializers.CharField(max_length=120, required=False, allow_blank=True)


class StaffSerializer(LabelSerializer):
    full_name = serializers.CharField(source="user.full_name", read_only=True)
    role_name = serializers.CharField(source="user.role.name", default=None, read_only=True)
    email = serializers.CharField(source="user.email", read_only=True)
    phone = serializers.CharField(source="user.phone", read_only=True)
    login_active = serializers.BooleanField(source="user.is_active", read_only=True)
    age = serializers.SerializerMethodField()

    class Meta:
        model = StaffProfile
        fields = ["id", "staff_code", "full_name", "role_name", "designation", "joining_date", "status",
                  "qualification", "experience_years", "date_of_birth", "age", "address", "emergency_contact",
                  "department", "email", "phone", "photo", "monthly_salary", "login_active"]
        read_only_fields = ["photo"]

    def get_age(self, obj):
        from .serializers import age_of
        return age_of(obj.date_of_birth)

    def to_representation(self, instance):
        data = super().to_representation(instance)
        user = self.context["request"].user
        data["department_name"] = instance.department.name if instance.department_id else None
        if not (user.has_code("salary.manage") or user.has_code("salary.view")):
            data.pop("monthly_salary", None)
        return data

    def validate(self, attrs):
        if "monthly_salary" in attrs and not self.context["request"].user.has_code("salary.manage"):
            raise PermissionDenied("Only people who manage salaries can change a salary.")
        return attrs


class StaffSummarySerializer(StaffSerializer):
    class Meta(StaffSerializer.Meta):
        fields = ["id", "staff_code", "full_name", "role_name", "designation", "joining_date", "status", "photo"]


class StaffViewSet(Resource):
    queryset = StaffProfile.objects.select_related("user__role").order_by("staff_code")
    read_codes = ("staff.view", "staff.manage", "salary.manage")
    write_codes = ("staff.manage",)
    search_fields = ["staff_code", "user__full_name"]

    def get_serializer_class(self):
        if self.action == "create":
            return StaffCreateSerializer
        return StaffSerializer if self.request.user.has_code("staff.manage") else StaffSummarySerializer

    @transaction.atomic
    def create(self, request, *args, **kwargs):
        data = StaffCreateSerializer(data=request.data)
        data.is_valid(raise_exception=True)
        values = dict(data.validated_data)
        require_can_grant(request.user, values["role"])
        if "monthly_salary" in values and not request.user.has_code("salary.manage"):
            raise PermissionDenied("Only people who manage salaries can set a salary.")
        user = create_account(**{k: values.pop(k) for k in ("full_name", "role", "password", "email", "phone") if k in values})
        try:
            staff = StaffProfile.objects.create(user=user, **values)
        except IntegrityError:
            raise ValidationError({"staff_code": "Already in use."})
        audit.record(request.user, "staff.create", staff)
        return Response(StaffSerializer(staff, context=self.get_serializer_context()).data, status=201)

    @action(detail=True, methods=["post"], parser_classes=[MultiPartParser])
    def photo(self, request, pk=None):
        """Upload a profile photo (JPEG or PNG, up to 2 MB)."""
        staff = self.get_object()
        if not request.user.has_code("staff.manage") and staff.user_id != request.user.pk:
            raise PermissionDenied()
        save_photo(staff, request.FILES.get("photo"))
        audit.record(request.user, "staff.photo", staff)
        return Response({"photo": request.build_absolute_uri(staff.photo.url)})

    def perform_update(self, serializer):
        require_can_grant(self.request.user, serializer.instance.user.role)
        before = serializer.instance.status
        with transaction.atomic():
            staff = self._save(serializer, "update")
            active = staff.status != "left"
            left_or_returned = (before == "left") != (staff.status == "left")
            if left_or_returned and staff.user_id != self.request.user.pk:
                staff.user.is_active = active
                staff.user.save()


class ParentSerializer(LabelSerializer):
    full_name = serializers.CharField(source="user.full_name", read_only=True)
    email = serializers.CharField(source="user.email", read_only=True)
    phone = serializers.CharField(source="user.phone", read_only=True)
    whatsapp_opt_in = serializers.BooleanField(required=False, write_only=True)

    class Meta:
        model = ParentProfile
        fields = ["id", "full_name", "email", "phone", "whatsapp_number", "whatsapp_opt_in",
                  "whatsapp_opt_in_at", "address"]
        read_only_fields = ["whatsapp_opt_in_at"]

    def update(self, instance, data):
        opt = data.pop("whatsapp_opt_in", None)
        if opt is not None:
            instance.whatsapp_opt_in_at = (instance.whatsapp_opt_in_at or timezone.now()) if opt else None
        if "whatsapp_number" in data:
            data["whatsapp_number"] = normalise_phone(data["whatsapp_number"]) or ""
        return super().update(instance, data)


class ParentViewSet(Resource):
    queryset = ParentProfile.objects.select_related("user").order_by("user__full_name")
    serializer_class = ParentSerializer
    read_codes = write_codes = ("parents.manage",)
    search_fields = ["user__full_name", "user__phone"]

    @transaction.atomic
    def create(self, request, *args, **kwargs):
        data = AccountFields(data=request.data)
        data.is_valid(raise_exception=True)
        user = create_account(role=Role.objects.get(slug="parent"), **data.validated_data)
        number = normalise_phone(serializers.CharField(allow_blank=True).run_validation(
            str(request.data.get("whatsapp_number") or ""))) or ""
        if len(number) > 16:
            raise ValidationError({"whatsapp_number": "Give one phone number."})
        opted = str(request.data.get("whatsapp_opt_in", "")).lower() in ("true", "1", "on")
        parent = ParentProfile.objects.create(user=user, whatsapp_number=number,
                                              whatsapp_opt_in_at=timezone.now() if opted else None)
        audit.record(request.user, "parent.create", parent)
        return Response(ParentSerializer(parent).data, status=201)


class GuardianSerializer(LabelSerializer):
    verified = serializers.BooleanField(required=False, write_only=True)

    class Meta:
        model = StudentGuardian
        fields = ["id", "student", "parent", "relation", "verified", "verified_at"]
        read_only_fields = ["verified_at"]

    def create(self, data):
        if data.pop("verified", False):
            data["verified_at"] = timezone.now()
        return super().create(data)

    def update(self, instance, data):
        if "verified" in data:
            data["verified_at"] = timezone.now() if data.pop("verified") else None
        return super().update(instance, data)


class GuardianViewSet(Resource):
    queryset = StudentGuardian.objects.all()
    serializer_class = GuardianSerializer
    read_codes = write_codes = ("parents.manage",)
    allow_delete = True
    filter_params = ("student", "parent")


class EnquiryViewSet(Resource):
    queryset = Enquiry.objects.all()
    serializer_class = serializer_for(Enquiry, read_only=["handled_by"])
    read_codes = write_codes = ("enquiries.manage",)
    search_fields = ["name", "phone"]
    filter_params = ("status",)

    def stamp(self):
        return {"handled_by": self.request.user}


class DepartmentViewSet(Resource):
    queryset = Department.objects.order_by("name")
    serializer_class = serializer_for(Department)
    read_codes = ("staff.view",)
    write_codes = ("staff.manage",)


class RoleSerializer(serializers.ModelSerializer):
    permissions = serializers.SlugRelatedField(slug_field="code", many=True, queryset=Permission.objects.all())

    class Meta:
        model = Role
        fields = ["id", "slug", "name", "is_system", "permissions"]
        read_only_fields = ["is_system"]


class RoleViewSet(Resource):
    queryset = Role.objects.prefetch_related("permissions").order_by("name")
    serializer_class = RoleSerializer
    read_codes = ("roles.manage", "staff.manage")
    write_codes = ("roles.manage",)

    def check(self, data, instance):
        if instance and instance.slug in ("super_admin", "student", "parent"):
            raise PermissionDenied("This built-in role cannot be changed.")
        if instance:
            require_can_grant(self.request.user, instance)
            if "slug" in data and data["slug"] != instance.slug and instance.is_system:
                raise PermissionDenied("Built-in role names are fixed.")
        wanted = {p.code for p in data.get("permissions", [])}
        if not wanted <= self.request.user.permission_codes():
            raise PermissionDenied("You cannot grant permissions you do not have.")


class StudentLoginView(APIView):
    """Give an admitted student their own sign-in."""

    @transaction.atomic
    def post(self, request, pk):
        from .access import visible_students

        if not request.user.has_code("students.manage"):
            raise PermissionDenied()
        student = visible_students(request.user).filter(pk=pk).first()
        if not student or student.user:
            raise ValidationError("Student not found or already has a sign-in.")
        data = AccountFields(data={**request.data, "full_name": student.full_name})
        data.is_valid(raise_exception=True)
        student.user = create_account(role=Role.objects.get(slug="student"), **data.validated_data)
        student.save()
        audit.record(request.user, "student.login_created", student)
        return Response({"detail": "Sign-in created."}, status=201)


class AccountStatusView(APIView):
    """Reset a password or switch an account on or off."""

    @transaction.atomic
    def post(self, request):
        if not has_any(request.user, ("staff.manage", "students.manage", "parents.manage")):
            raise PermissionDenied()
        identifier = str(request.data.get("identifier", "")).strip()
        user = (User.objects.filter(email=identifier.lower()).first() if "@" in identifier
                else User.objects.filter(phone=normalise_phone(identifier)).first() if normalise_phone(identifier) else None)
        if not user or user == request.user:
            raise ValidationError("Choose another existing account.")
        needed = {"student": "students.manage", "parent": "parents.manage"}.get(user.role_slug, "staff.manage")
        if not request.user.has_code(needed) or user.is_superuser:
            raise PermissionDenied()
        require_can_grant(request.user, user.role)
        if "is_active" in request.data:
            user.is_active = str(request.data["is_active"]).lower() == "true"
        password = request.data.get("password")
        if password:
            try:
                validate_password(password, user)
            except DjangoValidationError as error:
                raise ValidationError({"password": error.messages})
            user.set_password(password)
        user.save()
        audit.record(request.user, "account.update", user)
        return Response({"detail": "Account updated."})


class ChangePasswordView(APIView):
    def post(self, request):
        if not request.user.check_password(str(request.data.get("current", ""))):
            raise ValidationError({"current": "Incorrect password."})
        try:
            validate_password(str(request.data.get("password", "")), request.user)
        except DjangoValidationError as error:
            raise ValidationError({"password": error.messages})
        request.user.set_password(request.data["password"])
        request.user.must_change_password = False
        request.user.save()
        return Response({"detail": "Password changed. Sign in again."})


class RegisterSerializer(AccountFields):
    account_type = serializers.ChoiceField(choices=["parent", "student"])


class RegisterView(APIView):
    """Public sign-up. The new account can see nothing until the academy approves a link to a student."""

    authentication_classes = []
    permission_classes = []
    throttle_scope = "auth"

    @transaction.atomic
    def post(self, request):
        from rest_framework_simplejwt.tokens import RefreshToken

        from apps.accounts.serializers import MeSerializer

        data = RegisterSerializer(data=request.data)
        data.is_valid(raise_exception=True)
        values = dict(data.validated_data)
        kind = values.pop("account_type")
        user = create_account(role=Role.objects.get(slug=kind), **values)
        if kind == "parent":
            ParentProfile.objects.create(user=user)
        refresh = RefreshToken.for_user(user)
        return Response({"access": str(refresh.access_token), "refresh": str(refresh),
                         "user": MeSerializer(user).data}, status=201)


class AccessRequestViewSet(Resource):
    queryset = AccessRequest.objects.select_related("user")
    serializer_class = serializer_for(AccessRequest, read_only=["user", "state", "decided_by"])
    own_create = True
    http_method_names = ["get", "post"]

    @staticmethod
    def manager_code(user):
        return {"parent": "parents.manage", "student": "students.manage"}.get(user.role_slug)

    def scope(self, queryset):
        user = self.request.user
        if user.has_code("parents.manage") or user.has_code("students.manage"):
            return queryset
        return queryset.filter(user=user)

    def create(self, request, *args, **kwargs):
        user = request.user
        if user.role_slug not in ("parent", "student"):
            raise PermissionDenied("Only parents and students can ask to be linked.")
        code = str(request.data.get("student_code", "")).strip().upper()[:20]
        relation = "self" if user.role_slug == "student" else request.data.get("relation")
        if not code or relation not in ("father", "mother", "guardian", "self") or (user.role_slug == "parent" and relation == "self"):
            raise ValidationError("Give the student ID and your relationship.")
        if AccessRequest.objects.filter(user=user, state="pending").count() >= 5:
            raise ValidationError("You already have several pending requests.")
        _, created = AccessRequest.objects.get_or_create(user=user, student_code=code, state="pending",
                                                         defaults={"relation": relation})
        # Same answer whether or not the ID exists, so IDs cannot be guessed.
        return Response({"detail": "Request sent. The academy will check it and approve access."}, status=201 if created else 200)

    @action(detail=True, methods=["post"])
    @transaction.atomic
    def decide(self, request, pk=None):
        item = self.get_object()
        code = self.manager_code(item.user)
        if not code or not request.user.has_code(code):
            raise PermissionDenied()
        item = AccessRequest.objects.select_for_update().get(pk=item.pk)
        if item.state != "pending":
            raise ValidationError("Already decided.")
        if request.data.get("approve") in (True, "true"):
            from .models import StudentProfile

            student = StudentProfile.objects.filter(student_code=item.student_code).first()
            if not student:
                raise ValidationError("No student has this ID. Reject the request or correct the ID.")
            if item.user.role_slug == "student":
                if student.user_id and student.user_id != item.user_id:
                    raise ValidationError("This student already has a sign-in.")
                student.user = item.user
                student.save()
            else:
                link, _ = StudentGuardian.objects.get_or_create(
                    student=student, parent=item.user.parent_profile, defaults={"relation": item.relation})
                link.verified_at = timezone.now()
                link.save()
            item.state = "approved"
        else:
            item.state = "rejected"
        item.decided_by = request.user
        item.save()
        audit.record(request.user, f"access_request.{item.state}", item)
        return Response({"state": item.state})
