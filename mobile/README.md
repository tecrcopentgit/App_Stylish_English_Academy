# Mobile apps: Admin, Staff and Student

Three separate apps, installed and published separately, built from one shared package.

| App | Folder | For | Name on the phone |
|---|---|---|---|
| Admin | `admin_app` | Owners and administrators | SEA Admin |
| Staff | `staff_app` | Trainers, counsellors, accountants, office team | SEA Staff |
| Student | `student_app` | Students and parents (can register) | SEA Student |
| Shared code | `packages/sea_core` | Screens, theme, sign in, API | not an app |

Each app only lets its own people in. Someone who signs in to the wrong app is told which app to use and is not signed in.
The server still decides what every person may see or do.

Status: the source is written but **has not been compiled or run** (no Flutter SDK was available where it was written). Expect a few small fixes on the first build.

## First-time setup (once)

Needs Flutter installed. From this `mobile` folder:

- Windows: `powershell -ExecutionPolicy Bypass -File tools\setup_apps.ps1`
- macOS or Linux: `bash tools/setup_apps.sh`

This creates the android, ios and web folders for each app, sets the app names, adds the internet permission (plain `http` only in debug builds), adds the photo permission text for iOS, and makes the icons.

Then check the shared package:

    cd packages/sea_core
    flutter pub get
    flutter analyze
    flutter test

## Run an app

    cd admin_app
    flutter run -d edge --dart-define=API_URL=http://localhost:8000

- Android emulator: `--dart-define=API_URL=http://10.0.2.2:8000`
- Real phone on the same Wi-Fi: `--dart-define=API_URL=http://YOUR_PC_IP:8000`, and add that IP to `DJANGO_ALLOWED_HOSTS`.
- The backend must run with `DJANGO_DEBUG=true` for plain `http`. Releases must use an `https` API address.

## What each app has

- **Admin:** Dashboard with charts, Staff (add, view, remove, photo, salary, evaluations, performance), Students, Finance (fees, spending, salaries, pay), Course content with video upload, Settings and AI assistant.
- **Staff:** Home, Students (class, school, guardians, performance, fees), Course content and video upload, Fees, AI assistant, Settings. Tabs follow the person's permissions.
- **Student and parent:** Courses with curriculum, video, quizzes and progress, AI tutor, progress charts, fees, alerts, link a student.
- **Everyone:** animated splash and sign in, forced change of starter passwords, change password, sign out.

Not in the apps yet: online payment, assignment submission, push notifications. Use the web portal for those.

## Release

See `documentation/GUIDE.md`. The workflow `.github/workflows/mobile-release.yml` builds all three apps (Android bundles, and unsigned iOS builds that are signed in Xcode).
