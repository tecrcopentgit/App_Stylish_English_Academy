from django.contrib import admin

from .models import Batch, Course, Enrolment, StaffAssignment

for model in (Course, Batch, Enrolment, StaffAssignment):
    admin.site.register(model)
