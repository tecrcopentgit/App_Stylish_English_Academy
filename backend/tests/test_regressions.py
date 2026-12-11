"""Defects found in review. Each must stay fixed."""
from datetime import date

import pytest

from apps.academics.models import Course, Enrolment, StaffAssignment
from apps.finance.models import Expense, Invoice, Payment
from apps.finance.services import capture
from apps.lms.models import Assignment, AssignmentSubmission
from apps.people.models import StaffProfile
from apps.records.models import StaffEvaluation

from .test_modules import A, make_class, post, rows, world  # noqa: F401

pytestmark = pytest.mark.django_db


def test_editing_staff_does_not_reenable_login(world):  # noqa: F811
    post(world["as"](world["admin"]), "accounts/status/", {"identifier": world["trainer"].email, "is_active": False})
    staff = StaffProfile.objects.get(user=world["trainer"])
    world["as"](world["head_teacher"]).patch(f"{A}staff/{staff.pk}/", {"designation": "x"}, format="json")
    world["trainer"].refresh_from_db()
    assert not world["trainer"].is_active


def test_salary_is_once_per_month_and_cannot_be_moved(world):  # noqa: F811
    one, two = StaffProfile.objects.order_by("staff_code")
    accountant = world["as"](world["accountant"])
    first = post(accountant, "salaries/", {"staff": one.pk, "month": "2026-11-01", "basic": 100})
    assert post(accountant, "salaries/", {"staff": one.pk, "month": "2026-11-02", "basic": 100}).status_code == 400
    assert accountant.patch(f"{A}salaries/{first.data['id']}/", {"staff": two.pk}, format="json").status_code == 400
    own = StaffEvaluation.objects.create(staff=one, month=date(2026, 11, 1), score=2)
    assert world["as"](world["admin"]).patch(f"{A}evaluations/{own.pk}/", {"staff": two.pk}, format="json").status_code == 400


def test_small_or_part_fee_does_not_open_course(world):  # noqa: F811
    course = Course.objects.create(title="Paid", slug="paid", mode="online", price=5000, is_published=True)
    accountant = world["as"](world["accountant"])
    for kind, amount in (("registration", 100), ("course", 2000)):
        bill = post(accountant, "invoices/", {"student": world["s1"].pk, "course": course.pk, "kind": kind,
                                              "title": kind, "amount": amount, "due_date": str(date.today())}).data["id"]
        post(accountant, "payments/", {"invoice": bill, "amount": amount, "method": "cash"})
    assert not Enrolment.objects.filter(course=course).exists()
    rest = post(world["as"](world["s1"].user), f"courses/{course.pk}/enrol/").data["invoice"]
    assert Invoice.objects.get(pk=rest).amount == 3000
    post(accountant, "payments/", {"invoice": rest, "amount": 3000, "method": "cash"})
    assert Enrolment.objects.filter(course=course).exists()


def test_overpayment_is_flagged(world):  # noqa: F811
    bill = Invoice.objects.create(student=world["s1"], title="t", amount=100, due_date=date.today())
    for order in ("o1", "o2"):
        Payment.objects.create(invoice=bill, amount=100, method="razorpay", status="created", order_id=order)
    capture("o1", "p1")
    assert capture("o2", "p2").reference.startswith("OVERPAID")


def test_trainer_cannot_mark_other_batch_coursework(world):  # noqa: F811
    other = Course.objects.create(title="Other", slug="other", mode="offline")
    batch = other.batches.create(name="Z", start_date=date.today())
    StaffAssignment.objects.create(staff=StaffProfile.objects.get(user=world["trainer"]), batch=batch)
    Enrolment.objects.create(student=world["s1"], course=other, enrolled_on=date.today())  # not in the trainer's batch
    task = Assignment.objects.create(course=other, title="a", instructions="b")
    work = AssignmentSubmission.objects.create(assignment=task, student=world["s1"], answer="x")
    response = world["as"](world["trainer"]).patch(f"{A}submissions/{work.pk}/", {"marks": 1}, format="json")
    assert response.status_code == 404


def test_bad_input_gets_400_not_500(world):  # noqa: F811
    session = make_class(world).data["id"]
    admin = world["as"](world["admin"])
    assert post(admin, f"sessions/{session}/mark/", {"rows": ["x"]}).status_code == 400
    person = {"full_name": "P", "email": "pp@example.test", "password": "Long-Enough-9!"}
    assert post(admin, "parents/", {**person, "whatsapp_number": "9000000000 9000000001"}).status_code == 400
    assert post(admin, "whatsapp/send/", {"student_code": "S1", "template": "t", "parameters": 5}).status_code == 400
    Expense.objects.create(category="rent", amount=1, date=date.today(), note="a\x0bb")
    assert admin.get(A + "finance/export/").status_code == 200
