from datetime import timedelta

import requests
from django.db import transaction
from django.db.models import Exists, OuterRef
from django.utils import timezone
from rest_framework.decorators import action
from rest_framework.exceptions import NotFound, PermissionDenied, ValidationError
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.academics.models import Course, Enrolment
from apps.core.api import Resource, has_any, serializer_for, value_of
from apps.core.integrations import ProviderError, config
from apps.core.pdf import pdf_response
from apps.core.scope import taught_batches
from apps.messaging.services import notify_family
from apps.people.access import visible_students
from apps.people.models import StudentProfile

from .models import (Assignment, AssignmentSubmission, Certificate, CourseModule, Lesson, LessonProgress,
                     Question, Quiz, QuizAttempt)

LMS = ("lms.manage",)


def me_as_student(user):
    student = StudentProfile.objects.filter(user=user).first()
    if not student:
        raise PermissionDenied("Only a student can do this.")
    return student


def open_courses(user):
    """Courses whose lessons this user may open."""
    if user.has_code("lms.manage"):
        return Course.objects.all()
    if user.role_slug == "student":
        return Course.objects.filter(enrolments__student__user=user, enrolments__status__in=["active", "completed"])
    return Course.objects.filter(batches__in=taught_batches(user))


def complete_if_done(student, course):
    lessons = Lesson.objects.filter(module__course=course)
    if not lessons or LessonProgress.objects.filter(student=student, lesson__in=lessons, completed=True).count() < len(lessons):
        return
    for quiz in course.quizzes.filter(questions__isnull=False).distinct():
        attempts = QuizAttempt.objects.filter(quiz=quiz, student=student, submitted_at__isnull=False)
        if not any(a.total and a.score * 100 >= quiz.pass_percent * a.total for a in attempts):
            return
    _, created = Certificate.objects.get_or_create(student=student, course=course)
    if created:
        Enrolment.objects.filter(student=student, course=course, status="active").update(status="completed")
        notify_family(student, "courses", "Course completed", f"Certificate ready for {course.title}.")


class ModuleViewSet(Resource):
    queryset = CourseModule.objects.select_related("course")
    serializer_class = serializer_for(CourseModule)
    write_codes = LMS
    allow_delete = True
    filter_params = ("course",)

    def scope(self, queryset):
        return queryset.filter(course__in=open_courses(self.request.user))


class LessonViewSet(Resource):
    queryset = Lesson.objects.select_related("module__course")
    serializer_class = serializer_for(Lesson)
    write_codes = LMS
    allow_delete = True
    filter_params = ("module", "module__course")

    def scope(self, queryset):
        return queryset.filter(module__course__in=open_courses(self.request.user))

    @action(detail=True, methods=["post"])
    @transaction.atomic
    def progress(self, request, pk=None):
        lesson, student = self.get_object(), me_as_student(request.user)
        row, _ = LessonProgress.objects.get_or_create(student=student, lesson=lesson)
        try:
            row.position_seconds = max(0, int(request.data.get("position_seconds", row.position_seconds)))
        except (TypeError, ValueError):
            raise ValidationError({"position_seconds": "Whole seconds only."})
        row.completed = row.completed or request.data.get("completed") in (True, "true")
        row.save()
        if row.completed:
            complete_if_done(student, lesson.module.course)
        return Response({"position_seconds": row.position_seconds, "completed": row.completed})

    @action(detail=True)
    def playback(self, request, pk=None):
        """Short-lived signed link. Videos must be uploaded with signed URLs required."""
        lesson = self.get_object()
        if not lesson.video_uid:
            raise NotFound("This lesson has no video.")
        account, token, customer = config("CLOUDFLARE_ACCOUNT_ID", "CLOUDFLARE_STREAM_TOKEN", "CLOUDFLARE_CUSTOMER_CODE")
        try:
            reply = requests.post(
                f"https://api.cloudflare.com/client/v4/accounts/{account}/stream/{lesson.video_uid}/token",
                headers={"Authorization": f"Bearer {token}"}, timeout=15)
            reply.raise_for_status()
            signed = reply.json()["result"]["token"]
        except (requests.RequestException, KeyError, ValueError):
            raise ProviderError()
        return Response({"url": f"https://customer-{customer}.cloudflarestream.com/{signed}/iframe"})


class VideoUploadView(APIView):
    def post(self, request):
        if not request.user.has_code("lms.manage"):
            raise PermissionDenied()
        account, token = config("CLOUDFLARE_ACCOUNT_ID", "CLOUDFLARE_STREAM_TOKEN")
        try:
            reply = requests.post(f"https://api.cloudflare.com/client/v4/accounts/{account}/stream/direct_upload",
                                  headers={"Authorization": f"Bearer {token}"},
                                  json={"maxDurationSeconds": 7200, "requireSignedURLs": True}, timeout=15)
            reply.raise_for_status()
            result = reply.json()["result"]
        except (requests.RequestException, KeyError, ValueError):
            raise ProviderError()
        return Response({"upload_url": result["uploadURL"], "video_uid": result["uid"]})


class CourseOutlineView(APIView):
    def get(self, request, pk):
        course = open_courses(request.user).filter(pk=pk).first()
        if not course:
            raise NotFound("Enrol in this course to open it.")
        done = {}
        if request.user.role_slug == "student":
            done = {p.lesson_id: p for p in LessonProgress.objects.filter(student__user=request.user)}
        modules = [{"id": m.pk, "title": m.title, "lessons": [{
            "id": l.pk, "title": l.title, "content": l.content, "resource_url": l.resource_url,
            "has_video": bool(l.video_uid), "completed": bool(done.get(l.pk) and done[l.pk].completed),
            "position_seconds": done[l.pk].position_seconds if l.pk in done else 0,
        } for l in m.lessons.all()]} for m in course.modules.prefetch_related("lessons")]
        return Response({"id": course.pk, "title": course.title, "modules": modules,
                         "quizzes": [{"id": q.pk, "title": q.title, "minutes": q.time_limit_minutes} for q in course.quizzes.all()],
                         "assignments": list(course.assignments.values("id", "title", "instructions", "due_date"))})


class QuizViewSet(Resource):
    queryset = Quiz.objects.select_related("course")
    serializer_class = serializer_for(Quiz)
    write_codes = LMS
    filter_params = ("course",)

    def scope(self, queryset):
        return queryset.filter(course__in=open_courses(self.request.user))

    @action(detail=True, methods=["post"])
    @transaction.atomic
    def start(self, request, pk=None):
        quiz, student = self.get_object(), me_as_student(request.user)
        StudentProfile.objects.select_for_update().get(pk=student.pk)
        limit = timedelta(minutes=quiz.time_limit_minutes)
        attempts = QuizAttempt.objects.filter(quiz=quiz, student=student)
        attempt = attempts.filter(submitted_at=None, created_at__gt=timezone.now() - limit).first()
        if not attempt:
            if attempts.count() >= quiz.max_attempts:
                raise ValidationError("No attempts left.")
            attempt = QuizAttempt.objects.create(quiz=quiz, student=student)
        return Response({"attempt": attempt.pk, "ends_at": attempt.created_at + limit, "questions": [
            {"id": q.pk, "kind": q.kind, "text": q.text, "marks": q.marks,
             "options": ["True", "False"] if q.kind == "true_false" else q.options} for q in quiz.questions.all()]})


class SubmitQuizView(APIView):
    @transaction.atomic
    def post(self, request, pk):
        attempt = QuizAttempt.objects.select_for_update().filter(pk=pk, student__user=request.user).first()
        if not attempt or attempt.submitted_at:
            raise ValidationError("This attempt is not open.")
        deadline = attempt.created_at + timedelta(minutes=attempt.quiz.time_limit_minutes, seconds=30)
        answers = request.data.get("answers", {})
        if not isinstance(answers, dict):
            raise ValidationError({"answers": "Send an object."})
        if timezone.now() > deadline:
            answers = {}
        score = total = 0
        for q in attempt.quiz.questions.all():
            total += q.marks
            accepted = {a.strip().casefold() for a in q.answer.split("|")}
            if str(answers.get(str(q.pk), "")).strip().casefold() in accepted:
                score += q.marks
        attempt.answers, attempt.score, attempt.total, attempt.submitted_at = answers, score, total, timezone.now()
        attempt.save()
        complete_if_done(attempt.student, attempt.quiz.course)
        return Response({"score": score, "total": total, "late": timezone.now() > deadline})


class QuestionViewSet(Resource):
    queryset = Question.objects.select_related("quiz")
    serializer_class = serializer_for(Question)
    read_codes = write_codes = LMS
    allow_delete = True
    filter_params = ("quiz",)

    def check(self, data, instance):
        kind, options = value_of(data, instance, "kind"), value_of(data, instance, "options")
        answer = value_of(data, instance, "answer")
        if kind == "mcq" and (not isinstance(options, list) or len(options) < 2 or answer not in options):
            raise ValidationError("Give at least two options, and the answer must be one of them.")
        if kind == "true_false" and answer not in ("True", "False"):
            raise ValidationError({"answer": "True or False."})


class AttemptViewSet(Resource):
    queryset = QuizAttempt.objects.select_related("quiz", "student").filter(submitted_at__isnull=False)
    serializer_class = serializer_for(QuizAttempt, ["id", "quiz", "student", "score", "total", "submitted_at"])
    http_method_names = ["get"]

    def scope(self, queryset):
        if self.request.user.has_code("lms.manage"):
            return queryset
        return queryset.filter(student__in=visible_students(self.request.user))


class AssignmentViewSet(Resource):
    queryset = Assignment.objects.select_related("course")
    serializer_class = serializer_for(Assignment)
    write_codes = LMS
    filter_params = ("course",)

    def scope(self, queryset):
        return queryset.filter(course__in=open_courses(self.request.user))

    @action(detail=True, methods=["post"])
    def submit(self, request, pk=None):
        assignment, student = self.get_object(), me_as_student(request.user)
        answer = str(request.data.get("answer", "")).strip()
        if not answer:
            raise ValidationError({"answer": "Write your answer."})
        row = AssignmentSubmission.objects.filter(assignment=assignment, student=student).first()
        if row and row.marks is not None:
            raise ValidationError("Already marked.")
        AssignmentSubmission.objects.update_or_create(assignment=assignment, student=student, defaults={"answer": answer[:20000]})
        return Response({"detail": "Submitted."})


class SubmissionViewSet(Resource):
    queryset = AssignmentSubmission.objects.select_related("assignment__course", "student")
    serializer_class = serializer_for(AssignmentSubmission, read_only=["assignment", "student", "answer"])
    write_codes = ("lms.manage", "academics.record")
    http_method_names = ["get", "patch"]
    filter_params = ("assignment", "student")

    def scope(self, queryset):
        user = self.request.user
        if user.has_code("lms.manage"):
            return queryset
        if user.role_slug in ("student", "parent"):
            return queryset.filter(student__in=visible_students(user))
        own = Enrolment.objects.filter(student=OuterRef("student"), course=OuterRef("assignment__course"),
                                       status__in=["active", "completed"], batch__in=taught_batches(user))
        return queryset.filter(Exists(own))


class CertificateViewSet(Resource):
    queryset = Certificate.objects.select_related("student", "course")
    serializer_class = serializer_for(Certificate)
    http_method_names = ["get"]

    def scope(self, queryset):
        if self.request.user.has_code("lms.manage"):
            return queryset
        return queryset.filter(student__in=visible_students(self.request.user))

    @action(detail=True)
    def download(self, request, pk=None):
        c = self.get_object()
        return pdf_response("certificate.pdf", "Certificate of Completion", [
            f"This certifies that {c.student.full_name}", f"has completed the course {c.course.title}",
            f"on {timezone.localtime(c.created_at):%d %B %Y}.", " ", f"Certificate ID: {c.code}",
            " ", "Authorised signature: ______________________"], wide=True)


class VerifyCertificateView(APIView):
    authentication_classes = []
    permission_classes = [AllowAny]
    throttle_scope = "auth"

    def get(self, request, code):
        c = Certificate.objects.filter(code=code.upper()).select_related("student", "course").first()
        if not c:
            raise NotFound("No certificate has this ID.")
        return Response({"valid": True, "student": c.student.full_name, "course": c.course.title,
                         "issued": timezone.localtime(c.created_at).date()})
