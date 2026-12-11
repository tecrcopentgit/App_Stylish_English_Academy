from datetime import date

import pytest
from django.db import IntegrityError, transaction
from django.utils import timezone

from apps.academics.models import Batch, Course, Enrolment, StaffAssignment
from apps.core.models import AuditLog
from apps.people.models import ParentProfile, StaffProfile, StudentGuardian, StudentProfile

pytestmark = pytest.mark.django_db
URL = "/api/v1/students/"


def student(code, **extra):
    return StudentProfile.objects.create(student_code=code, full_name=f"Student {code}",
                                         admission_date=date.today(), **extra)


def codes(response):
    return [row["student_code"] for row in response.data["results"]]


def test_anonymous_is_refused(client_for):
    assert client_for().get(URL).status_code == 401


def test_parent_sees_only_verified_children(make_user, client_for):
    user = make_user("parent")
    parent = ParentProfile.objects.create(user=user)
    mine, pending, other = student("S1"), student("S2"), student("S3")
    StudentGuardian.objects.create(parent=parent, student=mine, relation="mother", verified_at=timezone.now())
    StudentGuardian.objects.create(parent=parent, student=pending, relation="mother")
    client = client_for(user)
    assert codes(client.get(URL)) == ["S1"]
    for hidden in (pending, other):
        assert client.get(f"{URL}{hidden.pk}/").status_code == 404


def test_student_sees_only_self(make_user, client_for):
    user = make_user("student")
    student("S1", user=user)
    student("S2")
    assert codes(client_for(user).get(URL)) == ["S1"]


def test_trainer_sees_assigned_batch_only_without_contact_details(make_user, client_for):
    user = make_user("english_trainer")
    staff = StaffProfile.objects.create(user=user, staff_code="T1", joining_date=date.today())
    course = Course.objects.create(title="Spoken", slug="spoken", mode="offline")
    batch = Batch.objects.create(course=course, name="Morning", start_date=date.today())
    assignment = StaffAssignment.objects.create(staff=staff, batch=batch)
    Enrolment.objects.create(student=student("S1"), course=course, batch=batch, enrolled_on=date.today())
    student("S2")
    response = client_for(user).get(URL)
    assert codes(response) == ["S1"]
    assert "phone" not in response.data["results"][0]
    assignment.ended_on = date.today()
    assignment.save()
    assert codes(client_for(user).get(URL)) == []


@pytest.mark.parametrize("role", ["accountant", "course_manager"])
def test_billing_and_course_roles_see_names_only(role, make_user, client_for):
    student("S1", phone="123")
    row = client_for(make_user(role)).get(URL).data["results"][0]
    assert row["student_code"] == "S1" and "phone" not in row and "address" not in row


@pytest.mark.parametrize("role,expected", [
    ("admin", 201), ("counsellor", 201), ("head_teacher", 201),
    ("english_trainer", 403), ("parent", 403), ("student", 403)])
def test_who_may_admit_students(role, expected, make_user, client_for):
    body = {"student_code": "N1", "full_name": "New", "admission_date": str(date.today())}
    assert client_for(make_user(role)).post(URL, body, format="json").status_code == expected
    assert AuditLog.objects.filter(action="student.create").count() == (expected == 201)


@pytest.mark.parametrize("role,expected", [("admin", 200), ("counsellor", 403), ("parent", 403)])
def test_dashboard_and_staff_are_restricted(role, expected, make_user, client_for):
    client = client_for(make_user(role))
    assert client.get("/api/v1/admin/dashboard/").status_code == expected
    assert client.get("/api/v1/staff/").status_code == expected


def test_dashboard_counts_real_rows(make_user, client_for):
    student("S1")
    student("S2", status="inactive")
    student("S3", status="enquiry")
    data = client_for(make_user("admin")).get("/api/v1/admin/dashboard/").data
    assert (data["total_students"], data["active_students"]) == (2, 1)
    assert len(data["admission_trend"]) == 6 and data["admission_trend"][-1]["admissions"] == 2


def test_database_blocks_duplicate_active_enrolment(db):
    course = Course.objects.create(title="IELTS", slug="ielts", mode="online")
    pupil = student("S1")
    Enrolment.objects.create(student=pupil, course=course, enrolled_on=date.today())
    with pytest.raises(IntegrityError), transaction.atomic():
        Enrolment.objects.create(student=pupil, course=course, enrolled_on=date.today())


def test_health_reports_database(client):
    assert client.get("/api/health/").json() == {"status": "ok", "database": "ok"}
