from django.db import migrations

CODE = ("performance.record", "Record tests, school results, talent and skill scores")
ROLES = ["admin", "head_teacher", "counsellor", "english_trainer"]


def apply(apps, schema_editor):
    Role = apps.get_model("accounts", "Role")
    Permission = apps.get_model("accounts", "Permission")
    perm, _ = Permission.objects.update_or_create(code=CODE[0], defaults={"description": CODE[1]})
    for role in Role.objects.filter(slug__in=ROLES + ["super_admin"]):
        role.permissions.add(perm)


class Migration(migrations.Migration):
    dependencies = [("accounts", "0006_assign_and_mark_permissions")]
    operations = [migrations.RunPython(apply, migrations.RunPython.noop)]
