from django.db import migrations

# Head teachers and counsellors admit students and set their sign-in passwords.
GRANTS = {"head_teacher": ["students.manage", "parents.manage"]}


def grant(apps, schema_editor):
    Role = apps.get_model("accounts", "Role")
    Permission = apps.get_model("accounts", "Permission")
    for slug, codes in GRANTS.items():
        role = Role.objects.filter(slug=slug).first()
        if role:
            role.permissions.add(*Permission.objects.filter(code__in=codes))


class Migration(migrations.Migration):
    dependencies = [("accounts", "0004_user_must_change_password")]
    operations = [migrations.RunPython(grant, migrations.RunPython.noop)]
