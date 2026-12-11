# Deployment (not yet performed)

1. Managed PostgreSQL and Redis. Set every variable in .env.example in the host's secret store.
2. DJANGO_DEBUG=false, real DJANGO_ALLOWED_HOSTS and CORS_ALLOWED_ORIGINS, SMTP settings,
   FRONTEND_RESET_URL, NUM_PROXIES to match the proxies in front of Django.
3. Build infrastructure/docker/backend.Dockerfile; run `python manage.py migrate` on each release,
   then `createsuperuser` once. Terminate TLS at the load balancer.
4. Serve /static/ for django-admin from a CDN or add WhiteNoise.
5. Portal on Vercel: root admin_portal, VITE_API_URL=https://api.your-domain, add an SPA rewrite.
6. Backups: daily `pg_dump -Fc "$DATABASE_URL" -f backup.dump` plus provider point-in-time recovery;
   test `pg_restore` into an empty database every month.
7. Monitor /api/health/ and collect container logs.
