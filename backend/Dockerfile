# Production FastAPI + LangGraph + MCP backend container
# Build from repository root:
#   docker build -f backend/Dockerfile -t ai-nations-backend .

FROM python:3.12-slim AS runtime

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    CATALOG_PATH=/app/client/data/building_catalog.json

WORKDIR /app/backend

# Copy shared building catalog first (changes rarely, caches well)
COPY client/data/building_catalog.json /app/client/data/building_catalog.json

# Install Python package + live LLM adapters + pgvector driver
COPY backend/pyproject.toml /app/backend/pyproject.toml
COPY backend/app /app/backend/app
RUN pip install --upgrade pip && pip install ".[live,db]"

# Drop root privileges
RUN adduser --disabled-password --gecos "" appuser \
    && chown -R appuser:appuser /app
USER appuser

EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/health', timeout=3)"

CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000", "--proxy-headers", "--forwarded-allow-ips=*"]
