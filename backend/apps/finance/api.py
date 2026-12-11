import json
from decimal import Decimal
from io import BytesIO

from django.db import transaction
from django.db.models import Sum
from django.http import HttpResponse
from django.utils import timezone
from openpyxl import Workbook
from openpyxl.cell.cell import ILLEGAL_CHARACTERS_RE
from rest_framework import serializers
from rest_framework.decorators import action
from rest_framework.exceptions import PermissionDenied, ValidationError
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.core import audit
from apps.core.api import LabelSerializer, Resource, has_any, serializer_for, value_of
from apps.core.integrations import config
from apps.core.pdf import pdf_response
from apps.people.access import visible_students
from apps.people.models import StaffProfile

from . import services
from .models import Expense, Income, Invoice, Payment, Refund, SalaryPayment, SalaryRecord

VIEW = ("finance.view", "finance.manage")
MANAGE = ("finance.manage",)


def family_or_finance(user, queryset, student_path):
    if has_any(user, VIEW):
        return queryset
    if user.role_slug in ("student", "parent"):
        return queryset.filter(**{f"{student_path}__in": visible_students(user)})
    return queryset.none()


class InvoiceSerializer(LabelSerializer):
    paid = serializers.DecimalField(max_digits=10, decimal_places=2, read_only=True)
    balance = serializers.DecimalField(max_digits=10, decimal_places=2, read_only=True)

    class Meta:
        model = Invoice
        fields = "__all__"

    def validate(self, data):
        amount = data.get("amount", getattr(self.instance, "amount", 0))
        if data.get("discount", getattr(self.instance, "discount", 0)) > amount:
            raise ValidationError({"discount": "Cannot exceed the amount."})
        return data


class InvoiceViewSet(Resource):
    queryset = Invoice.objects.select_related("student", "course")
    serializer_class = InvoiceSerializer
    write_codes = MANAGE
    filter_params = ("student", "cancelled", "due_date__lte")
    search_fields = ["student__full_name", "student__student_code", "title"]

    def scope(self, queryset):
        return family_or_finance(self.request.user, queryset, "student")

    def check(self, data, instance):
        if instance and instance.payments.filter(status="paid").exists() and any(
                k in data and data[k] != getattr(instance, k) for k in ("student", "amount", "discount", "cancelled", "course")):
            raise ValidationError("This invoice has payments. Refund them or raise a new invoice.")

    @action(detail=True, methods=["post"])
    def pay(self, request, pk=None):
        """Create a Razorpay order for the full balance. Payment is confirmed only server-side."""
        invoice = self.get_object()
        key, _ = config("RAZORPAY_KEY_ID", "RAZORPAY_KEY_SECRET")
        if invoice.balance <= 0:
            raise ValidationError("Nothing is due on this invoice.")
        payment = invoice.payments.filter(status="created", amount=invoice.balance, order_id__isnull=False).first()
        if not payment:
            order = services.razorpay("/orders", {"amount": int(invoice.balance * 100), "currency": "INR",
                                                  "receipt": str(invoice.pk)[:40]})
            payment = Payment.objects.create(invoice=invoice, amount=invoice.balance, method="razorpay",
                                             status="created", order_id=order["id"])
        return Response({"key": key, "order_id": payment.order_id, "amount": int(payment.amount * 100),
                         "currency": "INR", "name": invoice.title})


class VerifyPaymentView(APIView):
    def post(self, request):
        (secret,) = config("RAZORPAY_KEY_SECRET")
        order = str(request.data.get("razorpay_order_id", ""))
        gateway_id = str(request.data.get("razorpay_payment_id", ""))
        if not gateway_id or not services.signature_ok(f"{order}|{gateway_id}".encode(),
                                                        request.data.get("razorpay_signature", ""), secret):
            raise ValidationError("Payment could not be verified.")
        payment = services.capture(order, gateway_id)
        if not payment:
            raise ValidationError("Unknown order.")
        return Response({"status": payment.status})


class RazorpayWebhook(APIView):
    authentication_classes = []
    permission_classes = [AllowAny]
    throttle_classes = []

    def post(self, request):
        (secret,) = config("RAZORPAY_WEBHOOK_SECRET")
        raw = request.body
        if not services.signature_ok(raw, request.headers.get("X-Razorpay-Signature", ""), secret):
            raise PermissionDenied("Bad signature.")
        event = json.loads(raw)
        if event.get("event") == "payment.captured":
            entity = event["payload"]["payment"]["entity"]
            payment = Payment.objects.filter(order_id=entity.get("order_id")).first()
            if payment and entity.get("amount") == int(payment.amount * 100):
                services.capture(payment.order_id, entity["id"])
        return Response({"ok": True})


class PaymentViewSet(Resource):
    """Payments are never edited or deleted; mistakes are reversed with a refund."""

    queryset = Payment.objects.select_related("invoice__student")
    serializer_class = serializer_for(Payment, read_only=["status", "order_id", "gateway_payment_id", "paid_at", "recorded_by"])
    write_codes = MANAGE
    http_method_names = ["get", "post"]
    filter_params = ("invoice", "status", "method")

    def scope(self, queryset):
        return family_or_finance(self.request.user, queryset, "invoice__student")

    @transaction.atomic
    def perform_create(self, serializer):
        data = serializer.validated_data
        invoice = Invoice.objects.select_for_update().get(pk=data["invoice"].pk)
        if data["method"] == "razorpay":
            raise ValidationError({"method": "Online payments are recorded by the gateway."})
        if data["amount"] > invoice.balance:
            raise ValidationError({"amount": f"Only Rs.{invoice.balance} is due."})
        payment = serializer.save(recorded_by=self.request.user, paid_at=timezone.now())
        audit.record(self.request.user, "payment.record", payment)
        services.after_payment(payment)

    @action(detail=True)
    def receipt(self, request, pk=None):
        p = self.get_object()
        if p.status != "paid":
            raise ValidationError("No receipt for an unpaid transaction.")
        return pdf_response("receipt.pdf", "Fee receipt", [
            f"Receipt: {p.pk}", f"Date: {timezone.localtime(p.paid_at):%d %b %Y}",
            f"Student: {p.invoice.student}", f"For: {p.invoice.title}", f"Method: {p.get_method_display()}",
            f"Amount: Rs.{p.amount}", f"Balance remaining: Rs.{p.invoice.balance}"])


class RefundViewSet(Resource):
    queryset = Refund.objects.select_related("payment__invoice__student")
    serializer_class = serializer_for(Refund, read_only=["gateway_refund_id", "recorded_by"])
    read_codes = VIEW
    write_codes = MANAGE
    http_method_names = ["get", "post"]

    @transaction.atomic
    def perform_create(self, serializer):
        data = serializer.validated_data
        payment = Payment.objects.select_for_update().get(pk=data["payment"].pk)
        done = payment.refunds.aggregate(t=Sum("amount"))["t"] or 0
        if payment.status != "paid" or data["amount"] > payment.amount - done:
            raise ValidationError("The refund exceeds what was received.")
        gateway = ""
        if payment.method == "razorpay":
            gateway = services.razorpay(f"/payments/{payment.gateway_payment_id}/refund",
                                        {"amount": int(data["amount"] * 100)})["id"]
        refund = serializer.save(recorded_by=self.request.user, gateway_refund_id=gateway)
        audit.record(self.request.user, "refund.create", refund)


class ExpenseViewSet(Resource):
    queryset = Expense.objects.all()
    serializer_class = serializer_for(Expense)
    read_codes = VIEW
    write_codes = MANAGE
    filter_params = ("category", "date__gte", "date__lte")


class IncomeViewSet(Resource):
    queryset = Income.objects.all()
    serializer_class = serializer_for(Income)
    read_codes = VIEW
    write_codes = MANAGE


class SalarySerializer(LabelSerializer):
    net = serializers.DecimalField(max_digits=10, decimal_places=2, read_only=True)
    paid_on = serializers.DateField(source="payment.paid_on", default=None, read_only=True)

    class Meta:
        model = SalaryRecord
        fields = "__all__"

    def validate_month(self, value):
        return value.replace(day=1)


class SalaryViewSet(Resource):
    queryset = SalaryRecord.objects.select_related("staff__user")
    serializer_class = SalarySerializer
    write_codes = ("salary.manage",)
    filter_params = ("staff", "month")

    def scope(self, queryset):
        if has_any(self.request.user, ("salary.view", "salary.manage")):
            return queryset
        return queryset.filter(staff__user=self.request.user)

    def check(self, data, instance):
        if instance and hasattr(instance, "payment"):
            raise ValidationError("A paid salary cannot be changed.")
        if instance and "staff" in data and data["staff"] != instance.staff:
            raise ValidationError("A salary record cannot be moved to another person.")
        if value_of(data, instance, "staff").user_id == self.request.user.pk:
            raise PermissionDenied("Someone else must prepare your salary.")

    @action(detail=True, methods=["post"])
    @transaction.atomic
    def pay(self, request, pk=None):
        record = self.get_object()
        if not request.user.has_code("salary.manage") or record.staff.user_id == request.user.pk:
            raise PermissionDenied()
        record = SalaryRecord.objects.select_for_update().get(pk=record.pk)
        if SalaryPayment.objects.filter(record=record).exists():
            raise ValidationError("Already paid.")
        paid = SalaryPayment.objects.create(record=record, amount=record.net, paid_on=timezone.localdate(),
                                            reference=str(request.data.get("reference", ""))[:100])
        if record.net > 0:
            Expense.objects.create(category="salary", amount=record.net, date=paid.paid_on, note=str(record))
        audit.record(request.user, "salary.pay", record)
        return Response({"detail": "Marked as paid."})

    @action(detail=False, methods=["post"])
    @transaction.atomic
    def generate(self, request):
        """Prepare salary records for a month from each person's monthly salary. Existing ones are kept."""
        if not request.user.has_code("salary.manage"):
            raise PermissionDenied()
        try:
            month = serializers.DateField().run_validation(request.data.get("month") or str(timezone.localdate()))
        except serializers.ValidationError:
            raise ValidationError({"month": "Use a date like 2026-12-01."})
        month = month.replace(day=1)
        made = 0
        for staff in StaffProfile.objects.filter(status="active", monthly_salary__gt=0).exclude(user=request.user):
            record, created = SalaryRecord.objects.get_or_create(staff=staff, month=month, defaults={"basic": staff.monthly_salary})
            if created:
                made += 1
                audit.record(request.user, "salary.generate", record)
        return Response({"detail": f"{made} salary record(s) prepared for {month:%B %Y}."})

    @action(detail=True)
    def slip(self, request, pk=None):
        r = self.get_object()
        paid = getattr(r, "payment", None)
        return pdf_response("salary-slip.pdf", f"Salary slip, {r.month:%B %Y}", [
            f"Staff: {r.staff}", f"Status: {'Paid on ' + str(paid.paid_on) if paid else 'Not paid'}"], rows=[
            ["Component", "Rs."], ["Basic", r.basic], ["Allowances", r.allowances],
            ["Deductions", -r.deductions], ["Advance recovery", -r.advance], ["Net pay", r.net]])


def totals(start, end):
    def span(queryset, field):
        if start:
            queryset = queryset.filter(**{f"{field}__gte": start})
        if end:
            queryset = queryset.filter(**{f"{field}__lte": end})
        return queryset

    def total(queryset):
        return queryset.aggregate(t=Sum("amount"))["t"] or Decimal("0.00")

    fees = total(span(Payment.objects.filter(status="paid"), "paid_at__date")) - total(span(Refund.objects.all(), "created_at__date"))
    other = total(span(Income.objects.all(), "date"))
    expenses = span(Expense.objects.all(), "date")
    outstanding = sum((i.balance for i in Invoice.objects.filter(cancelled=False)), Decimal("0.00"))
    categories = {r["category"]: r["t"] for r in expenses.values("category").annotate(t=Sum("amount")).order_by("category")}
    return {"fees_collected": fees, "other_income": other, "income": fees + other, "expenses": total(expenses),
            "net": fees + other - total(expenses), "outstanding": outstanding,
            "salary": categories.get("salary", Decimal("0.00")), "expense_categories": categories}


def dates(request):
    field = serializers.DateField()
    return [field.run_validation(request.query_params[k]) if request.query_params.get(k) else None
            for k in ("from", "to")]


class FinanceSummaryView(APIView):
    def get(self, request):
        if not has_any(request.user, VIEW):
            raise PermissionDenied()
        return Response(totals(*dates(request)))


class FinanceExportView(APIView):
    def get(self, request):
        if not has_any(request.user, VIEW):
            raise PermissionDenied()
        start, end = dates(request)
        summary = totals(start, end)
        if request.query_params.get("type") == "pdf":
            return pdf_response("finance.pdf", f"Finance summary {start or 'start'} to {end or 'today'}",
                                rows=[["Item", "Rs."]] + [[k.replace("_", " ").title(), v] for k, v in summary.items()
                                                          if k != "expense_categories"])
        book = Workbook()
        sheet = book.active
        sheet.title = "Summary"
        for key, value in summary.items():
            if key != "expense_categories":
                sheet.append([key.replace("_", " ").title(), value])

        def safe(value):  # stop spreadsheet formula injection from typed notes
            if not isinstance(value, str):
                return value
            value = ILLEGAL_CHARACTERS_RE.sub("", value)
            return "'" + value if value[:1] in ("=", "+", "-", "@") else value

        payments = book.create_sheet("Payments")
        payments.append(["Date", "Student", "For", "Method", "Rs."])
        for p in Payment.objects.filter(status="paid").select_related("invoice__student"):
            day = timezone.localtime(p.paid_at).date()
            if (not start or day >= start) and (not end or day <= end):
                payments.append([day, safe(str(p.invoice.student)), safe(p.invoice.title), p.method, p.amount])
        expenses = book.create_sheet("Expenses")
        expenses.append(["Date", "Category", "Note", "Rs."])
        for e in Expense.objects.all():
            if (not start or e.date >= start) and (not end or e.date <= end):
                expenses.append([e.date, e.category, safe(e.note), e.amount])
        buffer = BytesIO()
        book.save(buffer)
        response = HttpResponse(buffer.getvalue(),
                                content_type="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet")
        response["Content-Disposition"] = 'attachment; filename="finance.xlsx"'
        return response
