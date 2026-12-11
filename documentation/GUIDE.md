# Test, run and release guide

## 1. What is finished, and what is not
Tested here: the backend API (55 automated tests on PostgreSQL), the web app for all roles (opened in a real browser for 7 roles), roles and permissions, fees, salary, attendance, marks, courses, quizzes, certificates, reports, analytics and exports.
Built but **not proven**, because they need your accounts and keys: Razorpay, WhatsApp, Gemini AI, Cloudflare video, push notifications (Firebase), e-mail.
**Not compiled**: the Flutter app (sign-in, home, students, profile only). The web app is complete for every role and works on phones; see section 6.
Not built: push notifications, Flutter screens beyond the above, live classes, ID cards, multi-branch restrictions.

## 2. Run on your computer
Needs Python 3.12+, Node 22+, PostgreSQL 16. Steps are in README.md. Then open http://localhost:5173.
Create the first admin: `python manage.py create_initial_admin --email <email> --password "<starter password>"`. The starter password must be changed at the first sign in (the apps and the web portal ask for it, and nothing else works until it is changed). `createsuperuser` also works but has no forced change.

## 3. Add real users (from the web app)
1. Admin: Staff > Add new (choose role). 2. Admissions > Parents > Add new. 3. Students > Admit student, then Account tools > Create student sign-in.
4. Parent-child links > Add new, tick "I have verified". 5. Courses, Batches, Trainer assignments, Enrolments.
Trainers then use Classes (attendance), Assessments (marks), Progress.

## 4. Test checklist (try each as the role named)
- Trainer: add a class, mark attendance, enter marks, open Progress. Cannot see other trainers' batches.
- Parent: sees only linked child, fees, receipts, reviewed summaries. Cannot see other children.
- Student: Courses, quizzes, certificate download, check-in code.
- Accountant: invoice, record payment, receipt, refund, salary slip, Excel/PDF export.
- Admin: Dashboard, Roles, Audit log.
Automated: `cd backend && pytest`, `cd admin_portal && npm test`.

## 5. Put it online (do this before any real users)
1. Buy a domain. Rent managed PostgreSQL, Redis, and a server (Render, AWS or similar).
2. Set every variable from .env.example on the server; `DJANGO_DEBUG=false`.
3. Deploy backend with infrastructure/docker/backend.Dockerfile; run `python manage.py migrate`.
4. Deploy admin_portal on Vercel with `VITE_API_URL=https://api.yourdomain`.
5. Daily database backups, and test a restore.
6. Integrations: Razorpay (KYC, keys, webhook URL /api/v1/payments/webhook/), WhatsApp (Meta business verification, approved templates, webhook /api/v1/whatsapp/webhook/), Gemini key, Cloudflare Stream.
7. Have a lawyer confirm children's-data consent for India (DPDP).

## 6. Phones: three routes
A. **Web app on phones (works today).** Open the site in Chrome/Safari > "Add to Home Screen". No store needed.
B. **Android store (Flutter).** On a computer with Flutter: follow mobile/README.md until `flutter analyze` and `flutter test` pass. Create a Google Play developer account (one-time fee; new personal accounts must run a closed test with a minimum number of testers for a minimum period before production, check Play Console for the current numbers). Create an upload keystore, add the GitHub secrets ANDROID_KEYSTORE_BASE64, ANDROID_KEYSTORE_PASSWORD, ANDROID_KEY_PASSWORD, ANDROID_KEY_ALIAS and variable API_URL (https). Run the "Mobile release build" workflow, download the .aab, upload in Play Console, add privacy policy and Data safety form, test, then release.
C. **iOS store.** Needs an Apple Developer Program membership (annual fee) and a Mac (or the macOS build runner). Create the app in App Store Connect, set the bundle ID, signing in Xcode (Product > Archive > Distribute), upload to TestFlight, test, then submit for review with a privacy policy and privacy answers.
Store rules: paid online courses sold inside an iOS/Android app may need the store's billing; check current Apple and Google policy, or sell fees outside the app.

## 7. Before real users
Change all demo passwords; remove the demo accounts; set HTTPS; read documentation/security.md open items; agree retention and consent wording with a lawyer.

## Daily automation

Run `python manage.py run_automations` once a day. It sends fee reminders, low-attendance alerts and "needs support" alerts, and will not repeat the same message within 7 days.
Windows: use Task Scheduler. Linux: `0 8 * * * cd /path/backend && python manage.py run_automations`.
