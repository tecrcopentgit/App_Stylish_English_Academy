# Delivering a working product to your client

Three things must exist for the client to have "a working app": a **server** (the backend and database, always on), **three installable apps** (Admin, Staff, Student) that point at that server, and the **accounts and documents** that let the institution run it without you. Do them in this order.

## 0. Prove it works before you hand it over

Run on your own computer, with a real phone or emulator, and tick every line.

- [ ] `pytest` in `backend` passes; `flutter analyze` and `flutter test` are clean in each app and in `packages/sea_core`.
- [ ] Sign in to SEA Admin with the starter admin, set a new password, add a staff member, admit a student, create the student's sign-in, assign the student to the staff member.
- [ ] Sign in to SEA Staff as that staff member: the student appears, attendance can be marked, a school exam result and a talent score can be added.
- [ ] Sign in to SEA Student as the student: the result and attendance appear; open a course, play a video.
- [ ] Admin: Overview shows today's attendance, Finance shows fees, "Prepare salaries" and Pay work, the leaderboard shows the staff member.
- [ ] Wrong password, expired session, no internet: each shows a clear message, no crash.

## 1. Put the server online (you do this once, on the client's account)

Use a small Linux server (2 CPU, 4 GB RAM is enough to start) from any provider, billed to the **client**, with a domain such as `api.client.com`.

1. Point the domain at the server. Install Docker, Docker Compose and Caddy (Caddy gets the HTTPS certificate for you).
2. Copy the project to the server. Create `.env` next to `docker-compose.yml` with real values: a new long random `DJANGO_SECRET_KEY` (never reuse your development one), `DJANGO_DEBUG=false`, `DJANGO_ALLOWED_HOSTS=api.client.com`, `CORS_ALLOWED_ORIGINS=https://portal.client.com`, a strong `POSTGRES_PASSWORD`, `DJANGO_SSL_REDIRECT=true`, `NUM_PROXIES=1`. Leave `REDIS_URL` empty unless you run Redis.
3. Start it: `docker compose up -d --build` (it applies migrations by itself).
4. Create the first administrator (use the credentials the client gave you; do not store them in the repository):

       docker compose exec backend python manage.py create_initial_admin --email <admin email> --password "<starter password>"

5. Caddy in front (file `/etc/caddy/Caddyfile`), then `systemctl reload caddy`:

       api.client.com {
         handle /media/* { reverse_proxy 127.0.0.1:5173 }
         reverse_proxy 127.0.0.1:8000
       }
       portal.client.com {
         reverse_proxy 127.0.0.1:5173
       }

6. Check `https://api.client.com/api/health/` answers. Uploaded photos are kept in the `media` volume.
7. Daily jobs (run `crontab -e` on the server):

       0 7 * * *  cd /srv/sea && docker compose exec -T backend python manage.py run_automations
       0 2 * * *  cd /srv/sea && docker compose exec -T db pg_dump -U academy academy | gzip > /srv/backups/academy-$(date +\%F).sql.gz

   Copy the backups off the server (another disk or storage bucket) and test a restore once.

## 2. Build the three apps pointing at that server

From `mobile`, run `tools\setup_apps.ps1` (or `.sh`) once. Then for each app folder (`admin_app`, `staff_app`, `student_app`):

**Android**
1. Create a signing key once and keep it safe (losing it means you cannot update the app): `keytool -genkey -v -keystore sea-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias sea`.
2. Add `android/key.properties` and wire it in `android/app/build.gradle` (Flutter docs: "Build and release an Android app").
3. Build: `flutter build appbundle --release --dart-define=API_URL=https://api.client.com` (for the Play Store) or `flutter build apk --release --dart-define=API_URL=https://api.client.com` (a file you can send directly).

**iPhone / iPad**
1. You need a Mac with Xcode and an Apple Developer account (paid yearly) in the **institution's** name.
2. `flutter build ipa --release --dart-define=API_URL=https://api.client.com`, then upload with Xcode or Transporter and release through TestFlight, then the App Store.

Always build with the `https://` address. Release builds refuse plain `http`.

## 3. Get the apps onto phones

- **Quickest, no store:** send the signed `.apk` files for Android (people must allow "install unknown apps"). iPhones cannot install outside the store without TestFlight or an enterprise account.
- **Proper:** publish the three apps from the institution's own Google Play and App Store accounts. Reviews take from hours to several days. Prepare a privacy policy page (the apps hold children's data) and screenshots.
- Staff and admin apps can be set to "unlisted / private" distribution so the public does not see them. Only the Student app needs to be public.

## 4. Hand over

Give the client, in this order, in person or by call:

1. The administrator's email and starter password, **privately**, then have them sign in and change it before you leave. Delete it from chat and email.
2. The server login, domain registrar login, Apple and Google developer accounts, the Android keystore file and its password. These must belong to the client, not to you.
3. `documentation/HANDOVER.md` and `GUIDE.md`, and the source code.
4. A 30 minute walkthrough: add staff, admit students, assign students to staff, mark attendance, record results, prepare and pay salaries, upload a course video.

Agree in writing: who pays for the server, domain, store accounts, SMS, WhatsApp, video streaming and AI usage; who is responsible for children's data; and what support you give after the handover (how long, how fast, what it costs).

## Known limits to tell the client honestly

- Online fee payment (Razorpay) works on the web portal only, not inside the apps yet.
- Push notifications and in-app assignment submission are not built.
- Selling courses inside the iOS or Android app falls under the stores' payment rules; check before enabling it.
