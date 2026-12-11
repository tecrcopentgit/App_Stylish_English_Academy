# Security and privacy

## In place
- Django password hashing and validators; no default or hardcoded credentials.
- 15-minute access tokens; refresh rotation with blacklist; password change revokes tokens.
- Deactivated accounts are rejected immediately.
- Server-side role permissions; student visibility decided in apps/people/access.py.
- Parents see a child only after the link is verified. Trainers get no contact details.
- Login rate limit and login history; CORS allow-list; HTTPS/HSTS settings when DEBUG is off.

## Open items before real users
- Web refresh token is in sessionStorage; move to an HttpOnly cookie with CSRF protection.
- Restrict /django-admin/ and /api/docs/ by network or disable in production; add 2FA for admins.
- Django admin edits are not written to AuditLog.
- Branch is stored but does not restrict access.
- Rate limits are per process unless REDIS_URL is set.
- Login limit is per IP only; add per-account lockout.

## Children's data (India)
The DPDP Rules were notified in November 2025, with most operating duties, including children's
data, due by May 2027. Under-18s need verifiable parental consent, with certain purpose-based
exemptions for educational institutions. Have a lawyer confirm what applies to the academy.
Consent and notice records are planned for Phase 2.
