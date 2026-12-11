import hashlib
import hmac
from datetime import date
from decimal import Decimal

import requests
from django.db import transaction
from django.utils import timezone

from apps.academics.models import Enrolment
from apps.core.integrations import ProviderError, config
from apps.messaging.services import notify_family

from .models import Invoice, Payment

RAZORPAY = "https://api.razorpay.com/v1"


def razorpay(path, body):
    key, secret = config("RAZORPAY_KEY_ID", "RAZORPAY_KEY_SECRET")
    try:
        response = requests.post(RAZORPAY + path, json=body, auth=(key, secret), timeout=15)
        response.raise_for_status()
        return response.json()
    except (requests.RequestException, ValueError):
        raise ProviderError()


def signature_ok(message: bytes, signature: str, secret: str):
    expected = hmac.new(secret.encode(), message, hashlib.sha256).hexdigest()
    return hmac.compare_digest(expected.encode(), str(signature).encode())


def covered(student, course):
    """How much of the course fee has been paid or discounted."""
    fees = Invoice.objects.filter(student=student, course=course, kind="course", cancelled=False)
    return sum((i.paid + i.discount for i in fees), Decimal(0))


def after_payment(payment):
    invoice = payment.invoice
    notify_family(invoice.student, "payments", "Payment received", f"Rs.{payment.amount} for {invoice.title}.")
    if invoice.kind == "course" and invoice.course and invoice.course.mode != "offline" \
            and covered(invoice.student, invoice.course) >= invoice.course.price:
        Enrolment.objects.get_or_create(student=invoice.student, course=invoice.course, status="active",
                                        defaults={"enrolled_on": date.today()})


@transaction.atomic
def capture(order_id, gateway_payment_id):
    """Mark a gateway order as paid exactly once, however many times we hear about it."""
    payment = Payment.objects.select_for_update().filter(order_id=order_id).first()
    if payment and payment.status != "paid":
        payment.status, payment.gateway_payment_id, payment.paid_at = "paid", gateway_payment_id, timezone.now()
        invoice = Invoice.objects.select_for_update().get(pk=payment.invoice_id)
        if payment.amount > invoice.balance:
            # The money was received, so it is recorded, and finance must return the excess.
            payment.reference = "OVERPAID: refund due"
        payment.save()
        after_payment(payment)
    return payment
