"""Creates the first administrator. Safe to run again: it never changes an existing account.

    python manage.py create_initial_admin --email you@example.com --password "starter-password"

The starter password must be changed at the first sign in, and nothing else works until it is.
"""
from django.contrib.auth.password_validation import validate_password
from django.core.exceptions import ValidationError
from django.core.management.base import BaseCommand, CommandError

from apps.accounts.models import Role, User


class Command(BaseCommand):
    help = "Create the first administrator with a starter password that must be changed at first sign in."

    def add_arguments(self, parser):
        parser.add_argument("--email", required=True)
        parser.add_argument("--password", required=True)
        parser.add_argument("--name", default="Administrator")

    def handle(self, *args, email, password, name, **options):
        email = email.strip().lower()
        if User.objects.filter(email=email).exists():
            self.stdout.write(f"{email} already exists. Nothing changed.")
            return
        try:
            validate_password(password)
        except ValidationError as error:
            raise CommandError(" ".join(error.messages))
        role = Role.objects.filter(slug="super_admin").first()
        if not role:
            raise CommandError("Run python manage.py migrate first.")
        user = User.objects.create_superuser(email=email, password=password, full_name=name)
        user.must_change_password = True
        user.save(update_fields=["must_change_password"])
        self.stdout.write(f"Created administrator {email}. The password must be changed at first sign in.")
