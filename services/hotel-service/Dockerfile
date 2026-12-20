FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

WORKDIR /service

COPY requirements.txt .
RUN pip install -r requirements.txt

COPY . .

# data/ — SQLite-файл сервиса (в compose сюда монтируется volume)
RUN useradd --create-home --uid 1000 appuser && mkdir -p /service/data && chown -R appuser /service
USER appuser

EXPOSE 8002

HEALTHCHECK --interval=10s --timeout=3s --start-period=20s --retries=5 \
    CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8002/health', timeout=2)" || exit 1

# SEED_DEMO=true — после миграций загрузить демоданные (seed идемпотентен, повтор ничего не дублирует)
CMD ["sh", "-c", "python -m app.wait_for_db && alembic upgrade head && if [ \"$SEED_DEMO\" = \"true\" ]; then python -m app.seed; fi && exec uvicorn app.main:app --host 0.0.0.0 --port 8002"]
