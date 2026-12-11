import pytest
from django.core.management import call_command

from apps.accounts.models import User

pytestmark = pytest.mark.django_db
A = "/api/v1/"


def test_initial_admin_must_change_starter_password(client_for):
    call_command("create_initial_admin", email="ad@sea.english", password="sea@admin_627005")
    call_command("create_initial_admin", email="ad@sea.english", password="something-else-9!")  # no change
    assert User.objects.get(email="ad@sea.english").check_password("sea@admin_627005")
    client = client_for()
    login = client.post(A + "auth/login/", {"identifier": "ad@sea.english", "password": "sea@admin_627005"}, format="json")
    assert login.status_code == 200 and login.data["user"]["must_change_password"] is True
    client.credentials(HTTP_AUTHORIZATION=f"Bearer {login.data['access']}")
    assert client.get(A + "auth/me/").status_code == 200
    assert client.get(A + "students/").status_code == 403
    assert client.get(A + "admin/dashboard/").status_code == 403
    assert client.post(A + "accounts/change-password/", {"current": "sea@admin_627005", "password": "New-Strong-Pass-48!"}, format="json").status_code == 200
    again = client_for()
    login = again.post(A + "auth/login/", {"identifier": "ad@sea.english", "password": "New-Strong-Pass-48!"}, format="json")
    again.credentials(HTTP_AUTHORIZATION=f"Bearer {login.data['access']}")
    assert login.data["user"]["must_change_password"] is False
    assert again.get(A + "admin/dashboard/").status_code == 200
