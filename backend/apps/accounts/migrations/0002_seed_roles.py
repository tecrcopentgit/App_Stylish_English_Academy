from django.db import migrations

PERMISSIONS = {
    "dashboard.view": "View the academy dashboard",
    "students.view_all": "View every student",
    "students.view_assigned": "View students in assigned batches",
    "students.manage": "Admit and edit students",
    "staff.view": "View staff records",
}
ADMIN = ["dashboard.view", "students.view_all", "students.manage", "staff.view"]
ROLES = {
    "super_admin": ("Super Admin", list(PERMISSIONS)),
    "admin": ("Admin", ADMIN),
    "head_teacher": ("Head Teacher", ["dashboard.view", "students.view_all", "staff.view"]),
    "english_trainer": ("English Trainer", ["students.view_assigned"]),
    "counsellor": ("Counsellor", ["students.view_all", "students.manage"]),
    "accountant": ("Accountant", []),
    "course_manager": ("Course Manager", []),
    "student": ("Student", []),
    "parent": ("Parent", []),
}


def seed(apps, schema_editor):
    Role = apps.get_model("accounts", "Role")
    Permission = apps.get_model("accounts", "Permission")
    perms = {code: Permission.objects.get_or_create(code=code, defaults={"description": text})[0]
             for code, text in PERMISSIONS.items()}
    for slug, (name, codes) in ROLES.items():
        role, _ = Role.objects.get_or_create(slug=slug, defaults={"name": name, "is_system": True})
        role.permissions.set([perms[c] for c in codes])


class Migration(migrations.Migration):
    dependencies = [("accounts", "0001_initial")]
    operations = [migrations.RunPython(seed, migrations.RunPython.noop)]
