from decimal import Decimal

from django.conf import settings
from django.core.validators import MinValueValidator
from django.db import models
from django.db.models import Sum

from apps.academics.models import Course
from apps.core.models import BaseModel
from apps.people.models import StaffProfile, StudentProfile

USER = settings.AUTH_USER_MODEL
POSITIVE = [MinValueValidator(Decimal("0.01"))]
NOT_NEGATIVE = [MinValueValidator(Decimal("0"))]


def money(**kwargs):
    kwargs.setdefault("validators", NOT_NEGATIVE)
    return models.DecimalField(max_digits=10, decimal_places=2, **kwargs)


class Invoice(BaseModel):
    """One fee or instalment owed by a student."""

    KINDS = [(k, k.title()) for k in ("course", "admission", "registration", "other")]
    student = models.ForeignKey(StudentProfile, on_delete=models.PROTECT, related_name="invoices")
    course = models.ForeignKey(Course, null=True, blank=True, on_delete=models.PROTECT)
    kind = models.CharField(max_length=20, choices=KINDS, default="course")
    title = models.CharField(max_length=160)
    amount = money(validators=POSITIVE)
    discount = money(default=0)
    discount_reason = models.CharField(max_length=200, blank=True)
    due_date = models.DateField()
    cancelled = models.BooleanField(default=False)

    class Meta:
        ordering = ["due_date", "created_at"]
        constraints = [models.CheckConstraint(
            condition=models.Q(amount__gt=0, discount__gte=0, discount__lte=models.F("amount")), name="invoice_amounts")]

    def __str__(self):
        return f"{self.student}: {self.title}"

    @property
    def paid(self):
        taken = self.payments.filter(status="paid").aggregate(t=Sum("amount"))["t"] or Decimal(0)
        back = Refund.objects.filter(payment__invoice=self).aggregate(t=Sum("amount"))["t"] or Decimal(0)
        return taken - back

    @property
    def balance(self):
        return Decimal(0) if self.cancelled else self.amount - self.discount - self.paid


class Payment(BaseModel):
    METHODS = [(m, m.replace("_", " ").title()) for m in ("cash", "upi", "card", "bank_transfer", "razorpay")]
    invoice = models.ForeignKey(Invoice, on_delete=models.PROTECT, related_name="payments")
    amount = money(validators=POSITIVE)
    method = models.CharField(max_length=20, choices=METHODS)
    status = models.CharField(max_length=10, default="paid", choices=[(s, s.title()) for s in ("created", "paid", "failed")])
    reference = models.CharField(max_length=100, blank=True)
    order_id = models.CharField(max_length=60, null=True, blank=True, unique=True)
    gateway_payment_id = models.CharField(max_length=60, null=True, blank=True, unique=True)
    paid_at = models.DateTimeField(null=True, blank=True)
    recorded_by = models.ForeignKey(USER, null=True, blank=True, on_delete=models.PROTECT)

    class Meta:
        ordering = ["-created_at"]
        constraints = [models.CheckConstraint(condition=models.Q(amount__gt=0), name="payment_positive")]

    def __str__(self):
        return f"{self.invoice}: Rs.{self.amount}"


class Refund(BaseModel):
    payment = models.ForeignKey(Payment, on_delete=models.PROTECT, related_name="refunds")
    amount = money(validators=POSITIVE)
    reason = models.CharField(max_length=300)
    gateway_refund_id = models.CharField(max_length=60, blank=True)
    recorded_by = models.ForeignKey(USER, on_delete=models.PROTECT)


class Expense(BaseModel):
    CATEGORIES = [(c, c.replace("_", " ").title()) for c in (
        "salary", "rent", "electricity", "internet", "learning_materials", "marketing", "maintenance", "other")]
    category = models.CharField(max_length=30, choices=CATEGORIES)
    amount = money(validators=POSITIVE)
    date = models.DateField()
    note = models.CharField(max_length=300, blank=True)

    class Meta:
        ordering = ["-date", "-created_at"]


class Income(BaseModel):
    """Income that is not a student fee."""

    amount = money(validators=POSITIVE)
    date = models.DateField()
    note = models.CharField(max_length=300)

    class Meta:
        ordering = ["-date", "-created_at"]


class SalaryRecord(BaseModel):
    staff = models.ForeignKey(StaffProfile, on_delete=models.PROTECT)
    month = models.DateField(help_text="First day of the month")
    basic = money()
    allowances = money(default=0)
    deductions = money(default=0)
    advance = money(default=0, help_text="Advance recovered from this month")

    class Meta:
        ordering = ["-month"]
        constraints = [models.UniqueConstraint(fields=["staff", "month"], name="one_salary_per_month")]

    def __str__(self):
        return f"{self.staff} {self.month:%b %Y}"

    @property
    def net(self):
        return self.basic + self.allowances - self.deductions - self.advance

    def clean(self):
        from django.core.exceptions import ValidationError

        if self.net < 0:
            raise ValidationError("Deductions and advance exceed the salary.")


class SalaryPayment(BaseModel):
    record = models.OneToOneField(SalaryRecord, on_delete=models.PROTECT, related_name="payment")
    paid_on = models.DateField()
    reference = models.CharField(max_length=100, blank=True)
    amount = money()
