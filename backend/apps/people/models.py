from django.conf import settings
from django.db import models

from apps.core.models import BaseModel, Branch


class Department(BaseModel):
    name = models.CharField(max_length=100, unique=True)

    def __str__(self):
        return self.name


class StaffProfile(BaseModel):
    class Status(models.TextChoices):
        ACTIVE = "active"
        ON_LEAVE = "on_leave"
        LEFT = "left"

    user = models.OneToOneField(settings.AUTH_USER_MODEL, on_delete=models.PROTECT, related_name="staff_profile")
    staff_code = models.CharField(max_length=20, unique=True)
    branch = models.ForeignKey(Branch, null=True, blank=True, on_delete=models.PROTECT)
    department = models.ForeignKey(Department, null=True, blank=True, on_delete=models.PROTECT)
    designation = models.CharField(max_length=100, blank=True)
    date_of_birth = models.DateField(null=True, blank=True)
    joining_date = models.DateField()
    qualification = models.CharField(max_length=200, blank=True)
    experience_years = models.DecimalField(max_digits=4, decimal_places=1, default=0)
    address = models.TextField(blank=True)
    emergency_contact = models.CharField(max_length=120, blank=True)
    monthly_salary = models.DecimalField(max_digits=10, decimal_places=2, default=0)
    photo = models.ImageField(upload_to="staff/", blank=True)
    status = models.CharField(max_length=20, choices=Status.choices, default=Status.ACTIVE)

    def __str__(self):
        return f"{self.staff_code} {self.user.full_name}"


class StudentProfile(BaseModel):
    class Status(models.TextChoices):
        ENQUIRY = "enquiry"
        ACTIVE = "active"
        SUSPENDED = "suspended"
        INACTIVE = "inactive"
        COMPLETED = "completed"

    user = models.OneToOneField(settings.AUTH_USER_MODEL, null=True, blank=True,
                                on_delete=models.PROTECT, related_name="student_profile")
    student_code = models.CharField(max_length=20, unique=True)
    full_name = models.CharField(max_length=150, db_index=True)
    branch = models.ForeignKey(Branch, null=True, blank=True, on_delete=models.PROTECT)
    date_of_birth = models.DateField(null=True, blank=True)
    phone = models.CharField(max_length=16, blank=True)
    address = models.TextField(blank=True)
    class Gender(models.TextChoices):
        FEMALE = "female"
        MALE = "male"
        OTHER = "other"

    gender = models.CharField(max_length=10, choices=Gender.choices, blank=True, db_index=True)
    standard = models.CharField(max_length=60, blank=True, db_index=True, help_text="Class or grade the student studies in")
    school = models.CharField(max_length=150, blank=True)
    email = models.EmailField(blank=True)
    photo = models.ImageField(upload_to="students/", blank=True)
    admission_date = models.DateField(db_index=True)
    status = models.CharField(max_length=20, choices=Status.choices, default=Status.ACTIVE, db_index=True)
    assigned_staff = models.ForeignKey("people.StaffProfile", null=True, blank=True, on_delete=models.SET_NULL,
                                       related_name="assigned_students",
                                       help_text="The staff member who looks after this student")

    class Meta:
        ordering = ["full_name", "student_code"]

    def __str__(self):
        return f"{self.student_code} {self.full_name}"


class ParentProfile(BaseModel):
    user = models.OneToOneField(settings.AUTH_USER_MODEL, on_delete=models.PROTECT, related_name="parent_profile")
    whatsapp_number = models.CharField(max_length=16, blank=True)
    whatsapp_opt_in_at = models.DateTimeField(null=True, blank=True)
    address = models.TextField(blank=True)

    def __str__(self):
        return self.user.full_name


class StudentGuardian(BaseModel):
    class Relation(models.TextChoices):
        FATHER = "father"
        MOTHER = "mother"
        GUARDIAN = "guardian"

    student = models.ForeignKey(StudentProfile, on_delete=models.CASCADE, related_name="guardians")
    parent = models.ForeignKey(ParentProfile, on_delete=models.CASCADE, related_name="children")
    relation = models.CharField(max_length=20, choices=Relation.choices)
    # A parent sees nothing until the academy has verified the link.
    verified_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        constraints = [models.UniqueConstraint(fields=["student", "parent"], name="unique_student_parent")]


class Enquiry(BaseModel):
    class Status(models.TextChoices):
        NEW = "new"
        FOLLOW_UP = "follow_up"
        ADMITTED = "admitted"
        CLOSED = "closed"

    name = models.CharField(max_length=150)
    phone = models.CharField(max_length=16)
    interest = models.CharField(max_length=160, blank=True)
    notes = models.TextField(blank=True)
    follow_up_on = models.DateField(null=True, blank=True)
    status = models.CharField(max_length=20, choices=Status.choices, default=Status.NEW)
    handled_by = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, blank=True, on_delete=models.SET_NULL)

    def __str__(self):
        return self.name


class AccessRequest(BaseModel):
    """A parent or student asking the academy to link them to a student record."""

    RELATIONS = [("father", "Father"), ("mother", "Mother"), ("guardian", "Guardian"), ("self", "Myself")]
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="access_requests")
    student_code = models.CharField(max_length=20)
    relation = models.CharField(max_length=10, choices=RELATIONS)
    state = models.CharField(max_length=10, default="pending",
                             choices=[("pending", "Pending"), ("approved", "Approved"), ("rejected", "Rejected")])
    decided_by = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, blank=True, on_delete=models.SET_NULL, related_name="+")

    class Meta:
        constraints = [models.UniqueConstraint(fields=["user", "student_code"], condition=models.Q(state="pending"),
                                               name="one_pending_request")]
