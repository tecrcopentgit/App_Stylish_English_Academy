import pytest

from apps.accounts.models import User

pytestmark = pytest.mark.django_db
A = "/api/v1/"
PW = "Str0ng-pass-99!"


def setup_pair(admin):
    t = admin.post(A + "staff/", {"full_name": "Trainer", "email": "t1@example.test", "password": PW, "role": "english_trainer",
                                  "staff_code": "T1", "joining_date": "2025-01-01"}, format="json").data["id"]
    other = admin.post(A + "staff/", {"full_name": "Other", "email": "t2@example.test", "password": PW, "role": "english_trainer",
                                      "staff_code": "T2", "joining_date": "2025-01-01"}, format="json").data["id"]
    s1 = admin.post(A + "students/", {"full_name": "Kid One", "student_code": "S1", "admission_date": "2026-01-01"}, format="json").data["id"]
    s2 = admin.post(A + "students/", {"full_name": "Kid Two", "student_code": "S2", "admission_date": "2026-01-01"}, format="json").data["id"]
    admin.post(f"{A}students/{s1}/assign/", {"staff": t}, format="json")
    admin.post(f"{A}students/{s2}/assign/", {"staff": other}, format="json")
    return t, s1, s2


def test_staff_records_results_for_their_students_only(make_user, client_for):
    admin = client_for(make_user("admin"))
    t, s1, s2 = setup_pair(admin)
    staff = client_for(User.objects.get(email="t1@example.test"))
    body = {"student": s1, "kind": "school_exam", "subject": "Maths", "title": "Term 1", "score": 72, "max_score": 100, "date": "2026-11-01"}
    assert staff.post(A + "performance/", body, format="json").status_code == 201
    assert staff.post(A + "performance/", {**body, "kind": "talent", "subject": "Singing", "title": "Contest", "score": 9, "max_score": 10}, format="json").status_code == 201
    assert staff.post(A + "performance/", {**body, "student": s2}, format="json").status_code == 403   # not theirs
    assert staff.post(A + "performance/", {**body, "score": 120}, format="json").status_code == 400    # above out-of
    assert staff.post(A + "performance/", {**body, "kind": "nonsense"}, format="json").status_code == 400
    assert staff.post(A + "performance/", {**body, "date": "2999-01-01"}, format="json").status_code == 400
    # admin sees them and the analytics reflect them
    listed = admin.get(f"{A}performance/?student={s1}").data["results"]
    assert len(listed) == 2
    facts = admin.get(f"{A}analytics/student/{s1}/").data
    assert {k["kind"] for k in facts["performance"]} == {"school_exam", "talent"}
    assert facts["combined_percent"] == 81.0   # (72 + 90) / 2
    # staff cannot edit someone else's record but can fix their own
    rid = listed[0]["id"]
    assert staff.patch(f"{A}performance/{rid}/", {"score": 8}, format="json").status_code == 200
    assert client_for(User.objects.get(email="t2@example.test")).patch(f"{A}performance/{rid}/", {"score": 10}, format="json").status_code in (403, 404)
    assert admin.delete(f"{A}performance/{rid}/").status_code == 204


def test_student_sees_own_results_and_staff_score_follows_assigned_students(make_user, client_for):
    admin = client_for(make_user("admin"))
    t, s1, s2 = setup_pair(admin)
    staff = client_for(User.objects.get(email="t1@example.test"))
    staff.post(A + "performance/", {"student": s1, "kind": "test", "title": "Unit test", "score": 40, "max_score": 50, "date": "2026-11-02"}, format="json")
    staff.post(A + "day-attendance/mark/", {"marks": [{"student": s1, "status": "present"}]}, format="json")
    # the student signs in with a login created by staff
    admin.post(f"{A}students/{s1}/create-login/", {"email": "kid1@example.test", "password": PW}, format="json")
    kid = client_for(User.objects.get(email="kid1@example.test"))
    assert [r["title"] for r in kid.get(A + "performance/").data["results"]] == ["Unit test"]
    assert kid.post(A + "performance/", {"student": s1, "kind": "test", "title": "x", "score": 1}, format="json").status_code == 403
    mine = kid.get(f"{A}analytics/student/{s1}/").data
    assert mine["combined_percent"] == 80.0 and mine["attendance_percent"] == 100.0
    staff_facts = admin.get(f"{A}analytics/staff/{t}/").data
    assert staff_facts["assigned_students"] == {"students": 1, "average_score": 80.0, "attendance": 100.0}
    assert staff_facts["components"]["student_results"] == 80.0
    other = admin.get(f"{A}analytics/staff/{[x for x in admin.get(A + 'staff/').data['results'] if x['staff_code'] == 'T2'][0]['id']}/").data
    assert other["assigned_students"]["average_score"] is None
