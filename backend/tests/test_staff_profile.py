import pytest

pytestmark = pytest.mark.django_db
A = "/api/v1/"


def test_staff_details_salary_and_performance(make_user, client_for):
    admin = client_for(make_user("admin"))
    made = admin.post(A + "staff/", {
        "full_name": "Asha Rao", "email": "asha@example.test", "phone": "9876543210", "password": "Str0ng-pass-99!",
        "role": "english_trainer", "staff_code": "T900", "joining_date": "2025-01-01",
        "date_of_birth": "1990-05-05", "monthly_salary": "25000.00", "qualification": "M.A. English"}, format="json")
    assert made.status_code == 201, made.data
    row = admin.get(f"{A}staff/{made.data['id']}/").data
    assert row["monthly_salary"] == "25000.00" and row["age"] >= 30 and row["email"] == "asha@example.test"
    facts = admin.get(f"{A}analytics/staff/{made.data['id']}/").data
    assert facts["score"] is None and "criteria" in facts
    assert admin.get(A + "analytics/staff-overview/").status_code == 200


def test_trainer_cannot_see_salaries_or_staff_analytics(make_user, client_for):
    admin = client_for(make_user("admin"))
    made = admin.post(A + "staff/", {
        "full_name": "B", "email": "b@example.test", "password": "Str0ng-pass-99!", "role": "english_trainer",
        "staff_code": "T901", "joining_date": "2025-01-01", "monthly_salary": "9000"}, format="json")
    trainer = client_for(make_user("english_trainer"))
    assert trainer.get(f"{A}analytics/staff/{made.data['id']}/").status_code == 403
    assert trainer.get(A + "analytics/staff-overview/").status_code == 403
    assert trainer.post(A + "staff/", {"monthly_salary": "1"}, format="json").status_code == 403


def test_salary_generate_and_pay(make_user, client_for):
    from django.core.management import call_command

    admin = client_for(make_user("admin"))
    admin.post(A + "staff/", {"full_name": "C", "email": "c@example.test", "password": "Str0ng-pass-99!",
                              "role": "english_trainer", "staff_code": "T902", "joining_date": "2025-01-01",
                              "monthly_salary": "12000"}, format="json")
    assert "1 salary" in admin.post(A + "salaries/generate/", {"month": "2026-12-15"}, format="json").data["detail"]
    assert "0 salary" in admin.post(A + "salaries/generate/", {"month": "2026-12-01"}, format="json").data["detail"]
    row = admin.get(A + "salaries/").data["results"][0]
    assert row["basic"] == "12000.00" and row["month"] == "2026-12-01"
    assert admin.post(f"{A}salaries/{row['id']}/pay/", {}, format="json").status_code == 200
    assert admin.get(A + "finance/summary/").data["salary"] == 12000
    call_command("run_automations")
