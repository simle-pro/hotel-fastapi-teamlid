FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

WORKDIR /app

COPY requirements.txt .
RUN pip install -r requirements.txt

COPY . .

# data/ — SQLite-файл сервиса (в compose сюда монтируется volume)
RUN useradd --create-home --uid 1000 appuser && mkdir -p /app/data && chown -R appuser /app
USER appuser

EXPOSE 8001

HEALTHCHECK --interval=10s --timeout=3s --start-period=20s --retries=5 \
    CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8001/health', timeout=2)" || exit 1

# ADMIN_EMAIL + ADMIN_PASSWORD — после миграций создать администратора (или повысить существующего)
CMD ["sh", "-c", "python -m app.scripts.wait_for_db && alembic upgrade head && if [ -n \"$ADMIN_EMAIL\" ] && [ -n \"$ADMIN_PASSWORD\" ]; then python -m app.scripts.create_admin \"$ADMIN_EMAIL\" \"$ADMIN_PASSWORD\"; fi && exec uvicorn app.main:app --host 0.0.0.0 --port 8001"]
