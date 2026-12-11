from django.db import migrations

PERMISSIONS = {
    "dashboard.view": "View the academy dashboard",
    "students.view_all": "View every student with contact details",
    "students.view_basic": "View every student's name and ID",
    "students.view_assigned": "View students in assigned batches",
    "students.manage": "Admit and edit students",
    "parents.manage": "Manage parents and verify child links",
    "enquiries.manage": "Manage admission enquiries",
    "staff.view": "View staff records",
    "staff.manage": "Create staff accounts and manage staff work",
    "roles.manage": "Create roles and assign permissions",
    "courses.manage": "Manage courses",
    "batches.manage": "Manage batches, timetables and trainer assignments",
    "enrolments.manage": "Manage enrolments",
    "attendance.manage": "Manage all attendance and approve corrections",
    "academics.record": "Record classes, attendance and marks for assigned batches",
    "academics.manage": "Manage all academic records",
    "reports.publish": "Approve and publish progress reports",
    "lms.manage": "Manage online lessons, quizzes and assignments",
    "finance.view": "View fees, income and expenses",
    "finance.manage": "Record fees, payments, refunds and expenses",
    "salary.view": "View all salary records",
    "salary.manage": "Prepare and pay salaries",
    "notifications.send": "Send announcements and WhatsApp updates",
    "audit.view": "View the audit log",
}
ROLES = {
    "super_admin": list(PERMISSIONS),
    "admin": list(PERMISSIONS),
    "head_teacher": ["dashboard.view", "students.view_all", "students.view_assigned", "staff.view", "staff.manage", "courses.manage",
                     "batches.manage", "enrolments.manage", "attendance.manage", "academics.record",
                     "academics.manage", "reports.publish", "lms.manage", "notifications.send"],
    "english_trainer": ["students.view_assigned", "academics.record", "reports.publish"],
    "counsellor": ["students.view_all", "students.manage", "parents.manage", "enquiries.manage", "enrolments.manage"],
    "accountant": ["students.view_basic", "finance.view", "finance.manage", "salary.view", "salary.manage"],
    "course_manager": ["students.view_basic", "courses.manage", "lms.manage", "enrolments.manage"],
}


def seed(apps, schema_editor):
    Role = apps.get_model("accounts", "Role")
    Permission = apps.get_model("accounts", "Permission")
    perms = {}
    for code, text in PERMISSIONS.items():
        perms[code], _ = Permission.objects.update_or_create(code=code, defaults={"description": text})
    for slug, codes in ROLES.items():
        Role.objects.get(slug=slug).permissions.set([perms[c] for c in codes])


class Migration(migrations.Migration):
    dependencies = [("accounts", "0002_seed_roles")]
    operations = [migrations.RunPython(seed, migrations.RunPython.noop)]
