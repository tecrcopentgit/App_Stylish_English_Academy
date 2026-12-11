import pytest
from django.core.cache import cache
from rest_framework.test import APIClient

from apps.accounts.models import Role, User

PASSWORD = "Test-only-Passw0rd!"


@pytest.fixture(autouse=True)
def _clean(settings):
    settings.SECURE_SSL_REDIRECT = False
    cache.clear()  # reset rate limits between tests


@pytest.fixture
def make_user(db):
    counter = iter(range(1000))

    def make(role, **extra):
        n = next(counter)
        extra.setdefault("email", f"{role}{n}@example.test")
        extra.setdefault("full_name", f"{role} {n}")
        return User.objects.create_user(password=PASSWORD, role=Role.objects.get(slug=role), **extra)

    return make


@pytest.fixture
def client_for():
    def make(user=None):
        client = APIClient()
        if user:
            client.force_authenticate(user)
        return client

    return make
