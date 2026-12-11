from datetime import date

import pytest

from apps.people.models import AccessRequest, StudentGuardian, StudentProfile

pytestmark = pytest.mark.django_db
A = "/api/v1/"
NEW = {"full_name": "New Parent", "email": "np@example.test", "password": "Long-Enough-9!", "account_type": "parent"}


def test_register_gives_login_but_no_data(client_for):
    kid = StudentProfile.objects.create(student_code="K1", full_name="Kid", admission_date=date.today())
    client = client_for()
    reply = client.post(A + "auth/register/", NEW, format="json")
    assert reply.status_code == 201 and reply.data["user"]["role"] == "parent"
    client.credentials(HTTP_AUTHORIZATION=f"Bearer {reply.data['access']}")
    assert client.get(A + "students/").data["results"] == []
    assert client.post(A + "auth/register/", NEW, format="json").status_code == 400


@pytest.mark.parametrize("bad", [{"account_type": "admin"}, {"account_type": "staff"}, {"password": "123"}])
def test_register_rejects_staff_roles_and_weak_passwords(client_for, bad):
    assert client_for().post(A + "auth/register/", {**NEW, **bad}, format="json").status_code == 400


def test_parent_link_needs_academy_approval(client_for, make_user):
    kid = StudentProfile.objects.create(student_code="K1", full_name="Kid", admission_date=date.today())
    client = client_for()
    token = client.post(A + "auth/register/", NEW, format="json").data["access"]
    client.credentials(HTTP_AUTHORIZATION=f"Bearer {token}")
    for code in ("k1", "NOPE"):  # unknown IDs get the same answer
        assert client.post(A + "access-requests/", {"student_code": code, "relation": "mother"}, format="json").status_code == 201
    assert client.get(A + "students/").data["results"] == []
    req = AccessRequest.objects.get(student_code="K1")
    assert client.post(f"{A}access-requests/{req.pk}/decide/", {"approve": True}, format="json").status_code == 403
    admin = client_for(make_user("admin"))
    assert admin.post(f"{A}access-requests/{AccessRequest.objects.get(student_code='NOPE').pk}/decide/", {"approve": True}, format="json").status_code == 400
    assert admin.post(f"{A}access-requests/{req.pk}/decide/", {"approve": True}, format="json").status_code == 200
    assert [s["student_code"] for s in client.get(A + "students/").data["results"]] == ["K1"]
    assert StudentGuardian.objects.get().verified_at


def test_student_claim_and_no_hijack(client_for, make_user):
    kid = StudentProfile.objects.create(student_code="K1", full_name="Kid", admission_date=date.today(), user=make_user("student"))
    client = client_for()
    token = client.post(A + "auth/register/", {**NEW, "account_type": "student"}, format="json").data["access"]
    client.credentials(HTTP_AUTHORIZATION=f"Bearer {token}")
    client.post(A + "access-requests/", {"student_code": "K1"}, format="json")
    admin = client_for(make_user("admin"))
    pk = AccessRequest.objects.get().pk
    assert admin.post(f"{A}access-requests/{pk}/decide/", {"approve": True}, format="json").status_code == 400
    assert client_for(make_user("trainer" if False else "english_trainer")).get(A + "access-requests/").status_code == 200
    assert client_for(make_user("english_trainer")).get(A + "access-requests/").data["results"] == []

