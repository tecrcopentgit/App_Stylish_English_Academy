import pytest

pytestmark = pytest.mark.django_db
A = "/api/v1/"
PW = "Str0ng-pass-99!"


def staff_body(code, role, email):
    return {"full_name": f"P {code}", "email": email, "password": PW, "role": role,
            "staff_code": code, "joining_date": "2025-01-01"}


def test_only_main_admin_manages_co_admins(make_user, client_for):
    main = client_for(make_user("super_admin", is_superuser=True))
    made = main.post(A + "staff/", staff_body("A1", "admin", "co@example.test"), format="json")
    assert made.status_code == 201, made.data
    co = client_for(made and __import__("apps.accounts.models", fromlist=["User"]).User.objects.get(email="co@example.test"))
    # a co-admin can run the academy but cannot add another co-admin or touch one
    assert co.post(A + "staff/", staff_body("A2", "admin", "co2@example.test"), format="json").status_code == 403
    assert co.post(A + "staff/", staff_body("T1", "english_trainer", "t1@example.test"), format="json").status_code == 201
    assert co.post(A + "accounts/status/", {"identifier": "co@example.test", "is_active": "false"}, format="json").status_code in (400, 403)
    # the main admin can switch a co-admin off, and nobody can switch off the main admin
    assert main.post(A + "accounts/status/", {"identifier": "co@example.test", "is_active": "false"}, format="json").status_code == 200
    main_user = main.handler._force_user
    assert co.post(A + "accounts/status/", {"identifier": main_user.email, "is_active": "false"}, format="json").status_code in (400, 403)


def test_admin_sets_staff_password_and_staff_sets_student_password(make_user, client_for):
    admin = client_for(make_user("admin"))
    t = admin.post(A + "staff/", staff_body("H1", "head_teacher", "h1@example.test"), format="json")
    assert t.status_code == 201
    assert admin.post(A + "accounts/status/", {"identifier": "h1@example.test", "password": "N3w-strong-pass-77!"}, format="json").status_code == 200
    from apps.accounts.models import User
    head = client_for(User.objects.get(email="h1@example.test"))
    s = head.post(A + "students/", {"full_name": "Kid", "student_code": "S1", "standard": "8", "gender": "female",
                                    "date_of_birth": "2013-03-03", "admission_date": "2026-01-01"}, format="json")
    assert s.status_code == 201, s.data
    r = head.post(f"{A}students/{s.data['id']}/create-login/", {"email": "kid@example.test", "password": PW}, format="json")
    assert r.status_code == 201, r.data
    assert head.post(A + "accounts/status/", {"identifier": "kid@example.test", "password": "Another-pass-88!"}, format="json").status_code == 200
    assert head.get(f"{A}students/{s.data['id']}/").data["login"] == "kid@example.test"
    # a plain trainer cannot create student accounts
    trainer = client_for(make_user("english_trainer"))
    assert trainer.post(f"{A}students/{s.data['id']}/create-login/", {"email": "x@example.test", "password": PW}, format="json").status_code == 403


def test_student_filters_by_class_gender_age(make_user, client_for):
    admin = client_for(make_user("admin"))
    for code, std, g, dob in [("S1", "8", "female", "2013-01-01"), ("S2", "8", "male", "2012-01-01"), ("S3", "10", "male", "2010-01-01")]:
        assert admin.post(A + "students/", {"full_name": code, "student_code": code, "standard": std, "gender": g,
                                            "date_of_birth": dob, "admission_date": "2026-01-01"}, format="json").status_code == 201
    names = lambda q: sorted(r["student_code"] for r in admin.get(A + "students/?" + q).data["results"])
    assert names("standard=8") == ["S1", "S2"]
    assert names("gender=male") == ["S2", "S3"]
    assert names("standard=8&gender=male") == ["S2"]
    assert names("min_age=14") == ["S2", "S3"]
    assert names("max_age=13") == ["S1"]
    f = admin.get(A + "students/facets/").data
    assert f["standards"] == ["10", "8"] and f["genders"] == ["female", "male", "other"]
