# Project status

See documentation/GUIDE.md for what is tested and what is not.

## Tested
- Backend: 55 automated tests (PostgreSQL) covering access rules, payments, attendance, marks, salary, courses, quizzes, certificates and 10 defects found in independent review.
- Web app: builds; 3 unit tests; opened in a real browser for admin, trainer, student, accountant, counsellor, head teacher and course manager with no errors; trainer attendance workflow passed.

## Built but unverified (needs your accounts or keys)
Razorpay, WhatsApp, Gemini, Cloudflare Stream, e-mail. Signature and duplicate handling are unit tested with simulated calls only.

## Not compiled
Flutter app (sign-in, home, students, profile). No Docker image has been built.

## Not built
Push notifications, Flutter screens beyond Phase 1, live classes, ID cards, branch-level access limits, mobile password reset, prediction accuracy on real data.

## Known issues
- Web refresh token is kept in sessionStorage; move to an HttpOnly cookie.
- Web page bundle is large (about 700 kB).
- Django admin edits are not in the audit log.
