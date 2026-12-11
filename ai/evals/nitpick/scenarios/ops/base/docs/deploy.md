# Deploying

1. Apply pending migrations in `migrations/` (`*.up.sql`, in order).
2. Roll out the new image.
3. Make sure `APP_TOKEN` is set in the runtime environment; the service refuses to start without it.
4. Check `GET /healthz`.
