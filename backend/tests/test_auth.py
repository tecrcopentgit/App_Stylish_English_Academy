import pytest
from django.core import mail
from django.db import IntegrityError

from apps.accounts.models import LoginHistory, User

from .conftest import PASSWORD

pytestmark = pytest.mark.django_db
LOGIN = "/api/v1/auth/login/"


def login(client, identifier, password=PASSWORD):
    return client.post(LOGIN, {"identifier": identifier, "password": password}, format="json")


def test_login_by_email_and_phone(make_user, client_for):
    make_user("admin", email="Boss@Example.test", phone="98765 43210")
    for identifier in ("BOSS@example.test", "9876543210", "+91 98765-43210"):
        response = login(client_for(), identifier)
        assert response.status_code == 200, identifier
        assert response.data["user"]["role"] == "admin"


def test_bad_password_and_inactive_account_are_rejected_and_logged(make_user, client_for):
    user = make_user("student")
    assert login(client_for(), user.email, "wrong").status_code == 401
    user.is_active = False
    user.save()
    assert login(client_for(), user.email).status_code == 401
    assert LoginHistory.objects.filter(user=user, success=False).count() == 2


def test_refresh_rotates_and_old_token_dies(make_user, client_for):
    client = client_for()
    old = login(client, make_user("admin").email).data["refresh"]
    first = client.post("/api/v1/auth/refresh/", {"refresh": old}, format="json")
    assert first.status_code == 200 and first.data["refresh"] != old
    assert client.post("/api/v1/auth/refresh/", {"refresh": old}, format="json").status_code == 401


def test_logout_blacklists_refresh_token(make_user, client_for):
    client = client_for()
    tokens = login(client, make_user("admin").email).data
    client.credentials(HTTP_AUTHORIZATION=f"Bearer {tokens['access']}")
    body = {"refresh": tokens["refresh"]}
    assert client.post("/api/v1/auth/logout/", body, format="json").status_code == 204
    assert client.post("/api/v1/auth/refresh/", body, format="json").status_code == 401


def test_deactivation_cuts_off_existing_access_token(make_user, client_for):
    user = make_user("admin")
    client = client_for()
    client.credentials(HTTP_AUTHORIZATION=f"Bearer {login(client, user.email).data['access']}")
    assert client.get("/api/v1/auth/me/").status_code == 200
    user.is_active = False
    user.save()
    assert client.get("/api/v1/auth/me/").status_code == 401


def test_password_reset_flow_revokes_old_tokens(make_user, client_for):
    user = make_user("parent")
    client = client_for()
    access = login(client, user.email).data["access"]
    client.post("/api/v1/auth/forgot-password/", {"email": user.email}, format="json")
    query = dict(p.split("=") for p in mail.outbox[0].body.split("?")[1].strip().split("&"))
    body = {**query, "password": "Another-Str0ng-One!"}
    assert client.post("/api/v1/auth/reset-password/", body, format="json").status_code == 200
    assert client.post("/api/v1/auth/reset-password/", body, format="json").status_code == 400
    client.credentials(HTTP_AUTHORIZATION=f"Bearer {access}")
    assert client.get("/api/v1/auth/me/").status_code == 401


def test_forgot_password_does_not_reveal_unknown_accounts(client_for):
    response = client_for().post("/api/v1/auth/forgot-password/", {"email": "no@example.test"}, format="json")
    assert response.status_code == 200 and not mail.outbox


def test_login_is_rate_limited(client_for):
    client = client_for()
    codes = [login(client, "x@example.test", "bad").status_code for _ in range(11)]
    assert codes[-1] == 429


def test_email_is_unique_ignoring_case(make_user):
    make_user("student", email="a@example.test")
    with pytest.raises(IntegrityError):
        User.objects.create_user(email="A@EXAMPLE.TEST", password=PASSWORD, full_name="Copy")
