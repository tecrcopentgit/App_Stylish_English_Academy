import pytest

from apps.accounts.models import User
from apps.people.models import StaffProfile

pytestmark = pytest.mark.django_db
A = "/api/v1/"
PW = "Str0ng-pass-99!"


def make_staff(admin, code, role="english_trainer"):
    r = admin.post(A + "staff/", {"full_name": f"Staff {code}", "email": f"{code.lower()}@example.test", "password": PW,
                                  "role": role, "staff_code": code, "joining_date": "2025-01-01"}, format="json")
    assert r.status_code == 201, r.data
    return r.data["id"]


def make_student(admin, code, **extra):
    r = admin.post(A + "students/", {"full_name": f"Kid {code}", "student_code": code, "admission_date": "2026-01-01",
                                     "standard": "8", "phone": "9000000000", **extra}, format="json")
    assert r.status_code == 201, r.data
    return r.data["id"]


def test_admin_assigns_and_staff_sees_and_marks(make_user, client_for):
    admin = client_for(make_user("admin"))
    ta = make_staff(admin, "T1")
    tb = make_staff(admin, "T2")
    s1, s2, s3 = (make_student(admin, c) for c in ("S1", "S2", "S3"))
    staff_a = client_for(User.objects.get(email="t1@example.test"))
    staff_b = client_for(User.objects.get(email="t2@example.test"))
    # before assignment a trainer sees nobody
    assert staff_a.get(A + "students/").data["count"] == 0
    assert admin.post(f"{A}students/{s1}/assign/", {"staff": ta}, format="json").status_code == 200
    assert admin.post(f"{A}students/{s2}/assign/", {"staff": ta}, format="json").status_code == 200
    assert admin.post(f"{A}students/{s3}/assign/", {"staff": tb}, format="json").status_code == 200
    rows = staff_a.get(A + "students/").data["results"]
    assert sorted(r["student_code"] for r in rows) == ["S1", "S2"]
    assert rows[0]["phone"] == "9000000000"          # full details for their own students
    # staff cannot mark or see someone else's student
    assert staff_a.get(f"{A}students/{s3}/").status_code == 404
    roster = staff_a.get(A + "day-attendance/roster/").data["rows"]
    assert len(roster) == 2
    bad = staff_a.post(A + "day-attendance/mark/", {"marks": [{"student": s3, "status": "present"}]}, format="json")
    assert bad.status_code in (403, 404)
    ok = staff_a.post(A + "day-attendance/mark/", {"marks": [{"student": s1, "status": "present"},
                                                             {"student": s2, "status": "absent"}]}, format="json")
    assert ok.status_code == 200, ok.data
    # correcting the same day updates rather than duplicating
    staff_a.post(A + "day-attendance/mark/", {"marks": [{"student": s2, "status": "late"}]}, format="json")
    # admin marks any student and sees the totals
    assert admin.post(A + "day-attendance/mark/", {"marks": [{"student": s3, "status": "present"}]}, format="json").status_code == 200
    summary = admin.get(A + "day-attendance/summary/").data
    assert summary["total"] == 3 and summary["present"] == 2 and summary["late"] == 1 and summary["unmarked"] == 0
    assert {r["name"]: r["present"] for r in summary["by_staff"]}["Staff T1"] == 1
    assert staff_a.get(A + "day-attendance/summary/").status_code == 403
    hist = admin.get(f"{A}day-attendance/history/?student={s2}").data
    assert hist["rows"][0]["status"] == "late"


def test_staff_may_take_and_hand_over_but_not_steal(make_user, client_for):
    admin = client_for(make_user("admin"))
    ta, tb = make_staff(admin, "T1"), make_staff(admin, "T2")
    s1 = make_student(admin, "S1")
    staff_a = client_for(User.objects.get(email="t1@example.test"))
    staff_b = client_for(User.objects.get(email="t2@example.test"))
    # a trainer cannot even see an unassigned student, so only managers hand those out; a counsellor can
    assert staff_a.post(f"{A}students/{s1}/assign/", {"staff": "me"}, format="json").status_code == 404
    admin.post(f"{A}students/{s1}/assign/", {"staff": ta}, format="json")
    assert staff_b.post(f"{A}students/{s1}/assign/", {"staff": "me"}, format="json").status_code == 404
    assert staff_a.post(f"{A}students/{s1}/assign/", {"staff": tb}, format="json").status_code == 200  # hand over
    assert staff_a.get(A + "students/").data["count"] == 0
    assert staff_b.get(A + "students/").data["count"] == 1


def test_no_future_marks_and_bad_status(make_user, client_for):
    admin = client_for(make_user("admin"))
    s1 = make_student(admin, "S1")
    assert admin.post(A + "day-attendance/mark/", {"date": "2999-01-01", "marks": [{"student": s1, "status": "present"}]}, format="json").status_code == 400
    assert admin.post(A + "day-attendance/mark/", {"marks": [{"student": s1, "status": "maybe"}]}, format="json").status_code == 400
