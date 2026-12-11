import hashlib
import hmac
import json
from datetime import date, timedelta
from decimal import Decimal

import pytest
from django.utils import timezone

from apps.academics.models import Batch, Course, Enrolment, StaffAssignment
from apps.accounts.models import Role, User
from apps.finance.models import Expense, Invoice, Payment, SalaryRecord
from apps.lms.models import Certificate, CourseModule, Lesson, Question, Quiz
from apps.messaging.models import Notification, WhatsAppMessageLog
from apps.people.models import ParentProfile, StaffProfile, StudentGuardian, StudentProfile
from apps.records.models import AssessmentResult, Attendance, ResultRevision
from ml_engine import analysis, prediction

pytestmark = pytest.mark.django_db
A = "/api/v1/"


@pytest.fixture
def world(make_user, client_for):
    """Two batches with different trainers, one family, one outsider."""
    course = Course.objects.create(title="Spoken", slug="spoken", mode="offline")
    batch = Batch.objects.create(course=course, name="A", start_date=date.today())
    other_batch = Batch.objects.create(course=course, name="B", start_date=date.today())
    people = {}
    for key, b, code in (("trainer", batch, "T1"), ("trainer2", other_batch, "T2")):
        user = make_user("english_trainer")
        staff = StaffProfile.objects.create(user=user, staff_code=code, joining_date=date.today())
        StaffAssignment.objects.create(staff=staff, batch=b)
        people[key] = user
    students = []
    for code, b in (("S1", batch), ("S2", other_batch)):
        user = make_user("student")
        s = StudentProfile.objects.create(student_code=code, full_name=f"Kid {code}", admission_date=date.today(), user=user)
        Enrolment.objects.create(student=s, course=course, batch=b, enrolled_on=date.today())
        students.append(s)
    parent = make_user("parent")
    profile = ParentProfile.objects.create(user=parent, whatsapp_number="+919000000000", whatsapp_opt_in_at=timezone.now())
    StudentGuardian.objects.create(parent=profile, student=students[0], relation="father", verified_at=timezone.now())
    for role in ("admin", "head_teacher", "accountant", "counsellor", "course_manager"):
        people[role] = make_user(role)
    return {"course": course, "batch": batch, "other_batch": other_batch, "s1": students[0], "s2": students[1],
            "parent": parent, "as": lambda who: client_for(who), **people}


def post(client, path, body=None):
    return client.post(A + path, body or {}, format="json")


def rows(response):
    return response.data["results"]


def make_class(world, who="trainer", batch="batch"):
    return post(world["as"](world[who]), "sessions/", {"batch": world[batch].pk, "date": str(date.today()), "topic": "Tenses"})


def test_trainer_cannot_touch_another_batch(world):
    assert make_class(world, "trainer", "other_batch").status_code == 403
    session = make_class(world, "trainer2", "other_batch").data["id"]
    client = world["as"](world["trainer"])
    assert client.get(f"{A}sessions/{session}/roster/").status_code == 404
    assert post(client, f"sessions/{session}/mark/", {"rows": []}).status_code == 404
    assert post(client, "assessments/", {"batch": world["other_batch"].pk, "title": "x", "skill": "grammar",
                                         "date": str(date.today()), "max_marks": 10}).status_code == 403


def test_attendance_marking_correction_and_family_view(world):
    session = make_class(world).data["id"]
    trainer = world["as"](world["trainer"])
    body = {"rows": [{"student": str(world["s1"].pk), "status": "absent", "participation": 3}]}
    assert post(trainer, f"sessions/{session}/mark/", body).data == {"saved": 1, "already_marked": 0}
    body["rows"][0]["status"] = "present"
    assert post(trainer, f"sessions/{session}/mark/", body).data == {"saved": 0, "already_marked": 1}
    assert Attendance.objects.get().status == "absent"
    assert Notification.objects.filter(user=world["parent"], category="attendance").count() == 1
    outsider = {"rows": [{"student": str(world["s2"].pk), "status": "present"}]}
    assert post(trainer, f"sessions/{session}/mark/", outsider).status_code == 400
    item = post(trainer, "corrections/", {"attendance": Attendance.objects.get().pk, "requested_status": "present",
                                          "reason": "Came late"}).data["id"]
    assert post(trainer, f"corrections/{item}/decide/", {"approve": True}).status_code == 403
    assert post(world["as"](world["head_teacher"]), f"corrections/{item}/decide/", {"approve": True}).status_code == 200
    assert Attendance.objects.get().status == "present"
    assert len(rows(world["as"](world["parent"]).get(A + "attendance/"))) == 1
    assert rows(world["as"](world["s2"].user).get(A + "attendance/")) == []


def test_qr_check_in_only_for_enrolled_students(world):
    session = make_class(world).data["id"]
    token = world["as"](world["trainer"]).get(f"{A}sessions/{session}/qr/").data["token"]
    assert post(world["as"](world["s2"].user), "attendance/qr/", {"token": token}).status_code == 400
    assert post(world["as"](world["s1"].user), "attendance/qr/", {"token": token}).data["status"] == "present"
    assert post(world["as"](world["s1"].user), "attendance/qr/", {"token": token + "x"}).status_code == 400


def test_marks_are_validated_history_kept_and_analysed(world):
    trainer = world["as"](world["trainer"])
    for i, marks in enumerate((4, 6, 8)):
        pk = post(trainer, "assessments/", {"batch": world["batch"].pk, "title": f"Test {i}", "skill": "grammar",
                                            "date": str(date.today() - timedelta(days=40 - i * 20)), "max_marks": 10}).data["id"]
        assert post(trainer, f"assessments/{pk}/marks/", {"rows": [{"student": str(world["s1"].pk), "marks": 11}]}).status_code == 400
        assert post(trainer, f"assessments/{pk}/marks/", {"rows": [{"student": str(world["s1"].pk), "marks": marks}]}).status_code == 200
    post(trainer, f"assessments/{pk}/marks/", {"rows": [{"student": str(world["s1"].pk), "marks": 9}]})
    assert ResultRevision.objects.get().marks == Decimal("8")
    data = world["as"](world["parent"]).get(f"{A}analytics/student/{world['s1'].pk}/").data
    assert data["overall_percent"] == 63.3 and data["skills"][0]["change_points"] == 30.0
    assert data["category"] == "Developing"
    assert world["as"](world["parent"]).get(f"{A}analytics/student/{world['s2'].pk}/").status_code == 404
    assert world["as"](world["trainer2"]).get(f"{A}analytics/student/{world['s1'].pk}/").status_code == 404
    assert world["as"](world["accountant"]).get(f"{A}analytics/student/{world['s1'].pk}/").status_code == 403
    assert world["as"](world["parent"]).get(f"{A}analytics/student/{world['s1'].pk}/report.pdf").content[:4] == b"%PDF"
    report = post(trainer, f"analytics/student/{world['s1'].pk}/generate-report/").data["id"]
    assert rows(world["as"](world["parent"]).get(A + "reports/")) == []
    assert post(trainer, f"reports/{report}/publish/").status_code == 200
    assert len(rows(world["as"](world["parent"]).get(A + "reports/"))) == 1
    overview = world["as"](world["head_teacher"]).get(A + "analytics/overview/")
    assert overview.status_code == 200 and overview.data["skills"][0]["results"] == 3


def test_classification_needs_enough_evidence():
    one = analysis.analyse([{"date": date.today(), "skill": "speaking", "percent": 95}], [], [],
                           {"excellent": 80, "good": 65, "developing": 50})
    assert one["category"] == "Not enough data yet"


def test_model_is_refused_without_data_and_has_no_leakage():
    assert prediction.train([])["trained"] is False
    history = [{"student": s, "skill": "grammar", "date": date(2026, 1, 1) + timedelta(days=7 * i),
                "percent": float(40 + 2 * i + (s % 3))} for s in range(30) for i in range(12)]
    frame = prediction.dataset(history)
    assert (frame.target > frame["last"]).all()  # features come only from earlier dates
    outcome = prediction.train(history)
    assert outcome["trained"] and outcome["metrics"][outcome["algorithm"]]["mae"] < outcome["metrics"]["baseline_last_score"]["mae"]


def invoice(world, amount=1000):
    return post(world["as"](world["accountant"]), "invoices/", {
        "student": world["s1"].pk, "title": "Fee", "amount": amount, "due_date": str(date.today())}).data["id"]


def test_payments_refunds_receipts_and_visibility(world):
    pk = invoice(world)
    accountant = world["as"](world["accountant"])
    assert post(world["as"](world["parent"]), "payments/", {"invoice": pk, "amount": 1, "method": "cash"}).status_code == 403
    assert post(accountant, "payments/", {"invoice": pk, "amount": 1500, "method": "cash"}).status_code == 400
    payment = post(accountant, "payments/", {"invoice": pk, "amount": 600, "method": "cash"}).data["id"]
    assert accountant.patch(f"{A}payments/{payment}/", {"amount": 1}, format="json").status_code == 405
    assert post(accountant, "refunds/", {"payment": payment, "amount": 700, "reason": "x"}).status_code == 400
    assert post(accountant, "refunds/", {"payment": payment, "amount": 100, "reason": "x"}).status_code == 201
    assert Invoice.objects.get().balance == Decimal("500")
    assert world["as"](world["parent"]).get(f"{A}payments/{payment}/receipt/").content[:4] == b"%PDF"
    for who in (world["s2"].user, world["trainer"], world["head_teacher"]):
        assert rows(world["as"](who).get(A + "invoices/")) == []
        assert world["as"](who).get(A + "finance/summary/").status_code == 403
    assert accountant.get(A + "finance/summary/").data["income"] == Decimal("500")
    assert accountant.get(A + "finance/export/").content[:2] == b"PK"
    assert "monthly_revenue" not in world["as"](world["head_teacher"]).get(A + "admin/dashboard/").data
    assert "monthly_revenue" in world["as"](world["admin"]).get(A + "admin/dashboard/").data


def test_razorpay_signatures_and_single_capture(world, settings):
    settings.INTEGRATIONS = {**settings.INTEGRATIONS, "RAZORPAY_KEY_SECRET": "k", "RAZORPAY_WEBHOOK_SECRET": "w"}
    inv = Invoice.objects.get(pk=invoice(world))
    Payment.objects.create(invoice=inv, amount=1000, method="razorpay", status="created", order_id="order_1")
    client = world["as"](world["parent"])
    bad = {"razorpay_order_id": "order_1", "razorpay_payment_id": "pay_1", "razorpay_signature": "nope"}
    assert post(client, "payments/verify/", bad).status_code == 400
    assert Payment.objects.get().status == "created"

    def hook(amount, secret="w"):
        body = json.dumps({"event": "payment.captured", "payload": {"payment": {"entity": {
            "id": "pay_1", "order_id": "order_1", "amount": amount}}}}).encode()
        return world["as"](None).post(A + "payments/webhook/", body, content_type="application/json",
                                      HTTP_X_RAZORPAY_SIGNATURE=hmac.new(secret.encode(), body, hashlib.sha256).hexdigest())

    assert hook(100000, "wrong").status_code == 403
    hook(100)
    assert Payment.objects.get().status == "created"
    hook(100000)
    hook(100000)
    good = {**bad, "razorpay_signature": hmac.new(b"k", b"order_1|pay_1", hashlib.sha256).hexdigest()}
    assert post(client, "payments/verify/", good).data["status"] == "paid"
    assert inv.balance == 0
    assert Notification.objects.filter(user=world["parent"], category="payments").count() == 1


def test_salary_privacy_and_single_payment(world):
    staff = StaffProfile.objects.get(user=world["trainer"])
    accountant = world["as"](world["accountant"])
    pk = post(accountant, "salaries/", {"staff": staff.pk, "month": "2026-11-01", "basic": 20000, "deductions": 500}).data["id"]
    assert len(rows(world["as"](world["trainer"]).get(A + "salaries/"))) == 1
    for who in ("trainer2", "head_teacher", "counsellor"):
        assert rows(world["as"](world[who]).get(A + "salaries/")) == []
        assert world["as"](world[who]).get(f"{A}salaries/{pk}/slip/").status_code == 404
    assert post(world["as"](world["trainer"]), f"salaries/{pk}/pay/").status_code == 403
    assert post(accountant, f"salaries/{pk}/pay/").status_code == 200
    assert post(accountant, f"salaries/{pk}/pay/").status_code == 400
    assert Expense.objects.get().amount == Decimal("19500")


def test_online_course_quiz_certificate(world):
    course = Course.objects.create(title="Online", slug="online", mode="online", price=500, is_published=True)
    lesson = Lesson.objects.create(module=CourseModule.objects.create(course=course, title="M"), title="L")
    quiz = Quiz.objects.create(course=course, title="Q", max_attempts=1)
    question = Question.objects.create(quiz=quiz, kind="mcq", text="?", options=["a", "b"], answer="b")
    student = world["as"](world["s1"].user)
    assert student.get(f"{A}courses/{course.pk}/outline/").status_code == 404
    bill = post(student, f"courses/{course.pk}/enrol/").data["invoice"]
    assert student.get(f"{A}courses/{course.pk}/outline/").status_code == 404
    post(world["as"](world["accountant"]), "payments/", {"invoice": bill, "amount": 500, "method": "upi"})
    assert student.get(f"{A}courses/{course.pk}/outline/").status_code == 200
    assert student.get(A + "questions/").status_code == 403
    started = post(student, f"quizzes/{quiz.pk}/start/").data
    assert "answer" not in started["questions"][0]
    result = post(student, f"quiz-attempts/{started['attempt']}/submit/", {"answers": {str(question.pk): "b"}})
    assert result.data["score"] == 1
    assert post(student, f"quizzes/{quiz.pk}/start/").status_code == 400
    assert post(student, f"lessons/{lesson.pk}/progress/", {"completed": True}).status_code == 200
    certificate = Certificate.objects.get()
    assert world["as"](None).get(f"{A}certificates/verify/{certificate.code}/").data["valid"]
    assert student.get(f"{A}certificates/{certificate.pk}/download/").content[:4] == b"%PDF"
    assert world["as"](world["s2"].user).get(f"{A}certificates/{certificate.pk}/download/").status_code == 404


def test_nobody_can_escalate(world, make_user):
    head = world["as"](world["head_teacher"])
    new = {"full_name": "New", "email": "n@example.test", "password": "Long-Enough-9!", "staff_code": "N1",
           "joining_date": str(date.today())}
    assert post(head, "staff/", {**new, "role": "admin"}).status_code == 403
    assert post(head, "staff/", {**new, "role": "super_admin"}).status_code == 403
    assert post(head, "staff/", {**new, "role": "english_trainer"}).status_code == 201
    boss = make_user("admin")
    assert post(head, "accounts/status/", {"identifier": boss.email, "password": "Hijacked-Pass-1!"}).status_code == 403
    assert post(head, "roles/", {"slug": "x", "name": "x", "permissions": ["audit.view"]}).status_code == 403
    admin = world["as"](world["admin"])
    assert post(admin, "roles/", {"slug": "desk", "name": "Front desk", "permissions": ["enquiries.manage"]}).status_code == 201
    role = Role.objects.get(slug="super_admin")
    assert admin.patch(f"{A}roles/{role.pk}/", {"name": "x"}, format="json").status_code == 403
    for who in ("trainer", "parent"):
        client = world["as"](world[who])
        for path in ("parents/", "guardians/", "enquiries/", "audit-log/", "refunds/", "expenses/", "whatsapp/", "roles/"):
            assert client.get(A + path).status_code == 403, (who, path)


def test_integrations_fail_clearly_when_not_configured(world, settings):
    settings.INTEGRATIONS = {k: "" for k in settings.INTEGRATIONS}
    assert post(world["as"](world["s1"].user), "ai/chat/", {"message": "hi"}).status_code == 503
    assert post(world["as"](world["parent"]), f"invoices/{invoice(world)}/pay/").status_code == 503
    body = {"student_code": "S1", "template": "update", "parameters": ["a"]}
    admin = world["as"](world["admin"])
    first = post(admin, "whatsapp/send/", body).data[0]
    assert first["status"] == "failed" and first["manual_link"].startswith("https://wa.me/")
    assert post(admin, "whatsapp/send/", body).data[0]["duplicate"]
    assert WhatsAppMessageLog.objects.count() == 1


def test_announcements_leave_and_staff_checkin(world):
    post(world["as"](world["admin"]), "announcements/", {"title": "Holiday", "body": "Closed", "audience": "parents"})
    assert Notification.objects.filter(title="Holiday").count() == 1
    trainer = world["as"](world["trainer"])
    assert post(trainer, "staff-attendance/check-in/").status_code == 200
    assert post(trainer, "staff-attendance/check-out/").status_code == 200
    leave = post(trainer, "leave/", {"start_date": "2026-12-20", "end_date": "2026-12-21", "reason": "Family"}).data["id"]
    assert post(trainer, f"leave/{leave}/decide/", {"approve": True}).status_code == 403
    assert post(world["as"](world["head_teacher"]), f"leave/{leave}/decide/", {"approve": True}).status_code == 200
