# Handing the product to the institution

## What the institution receives

- Three phone apps: **SEA Admin** (owners), **SEA Staff** (trainers and office team), **SEA Student** (students and parents).
- The web portal (same accounts) for bulk work, reports and batches.
- One server (backend and database). The apps talk to it over HTTPS.

## Before giving it to the client (you do this)

1. Deploy the backend (documentation/deployment.md) and set a long random `DJANGO_SECRET_KEY`, `DJANGO_DEBUG=false`, the real domain in `DJANGO_ALLOWED_HOSTS`, and the production database password.
2. Create the first administrator with a starter password you will tell the client in private:

       python manage.py create_initial_admin --email <admin email> --password "<starter password>"

   The command never changes an account that already exists. The administrator must set their own password at the first sign in. Until then the account can do nothing else.
3. Build the apps with the production address: `--dart-define=API_URL=https://your-domain`.
4. Publish the three apps (Google Play and the App Store) under the institution's own developer accounts.

For the full step-by-step (server, signing, stores, handover meeting) see CLIENT_DELIVERY.md.

Do not keep the starter password in chat, email or the code repository after the first sign in.

## What the institution does first

1. Open **SEA Admin**, sign in with the starter details, choose a new password.
2. Add the team: Staff tab, add-person button. Staff then sign in to **SEA Staff**.
3. Set each person's monthly salary on their profile. Each month use Finance, Salaries, "Prepare salaries" and then Pay.
4. Create courses and upload lessons and videos (Content tab).
5. Admit students (Students tab). Parents install **SEA Student**, register, and send a link request. The admin approves it in Settings, Parent and student requests.
6. Schedule the daily reminders: `python manage.py run_automations`.

## Things to agree with the client in writing

- Who is responsible for student data (children's data has legal duties in India under the DPDP Rules; the institution should confirm the details with a lawyer).
- Backups of the database and of uploaded photos.
- Store rules: selling courses inside an iOS or Android app can be subject to the stores' payment rules. Check before enabling in-app purchase of courses.
- Who pays for the server, SMS, WhatsApp, video streaming and AI usage.
