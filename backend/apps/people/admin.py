from django.contrib import admin

from .models import Department, ParentProfile, StaffProfile, StudentGuardian, StudentProfile

for model in (Department, ParentProfile, StaffProfile, StudentGuardian, StudentProfile):
    admin.site.register(model)
