from django.db import migrations

NEW = {
    "students.assign": "Take, hand over or assign students to staff",
    "attendance.mark": "Mark daily attendance for the students under your care",
}
GRANTS = {
    "admin": ["students.assign", "attendance.mark"],
    "head_teacher": ["students.assign", "attendance.mark"],
    "counsellor": ["students.assign", "attendance.mark"],
    "english_trainer": ["students.assign", "attendance.mark"],
    "course_manager": [],
}


def apply(apps, schema_editor):
    Role = apps.get_model("accounts", "Role")
    Permission = apps.get_model("accounts", "Permission")
    for code, text in NEW.items():
        Permission.objects.update_or_create(code=code, defaults={"description": text})
    for slug, codes in GRANTS.items():
        role = Role.objects.filter(slug=slug).first()
        if role and codes:
            role.permissions.add(*Permission.objects.filter(code__in=codes))
    # the admin roles hold every permission
    for slug in ("super_admin", "admin"):
        role = Role.objects.filter(slug=slug).first()
        if role:
            role.permissions.set(Permission.objects.all())


class Migration(migrations.Migration):
    dependencies = [("accounts", "0005_staff_manage_students")]
    operations = [migrations.RunPython(apply, migrations.RunPython.noop)]
