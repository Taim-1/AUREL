FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1

WORKDIR /app

COPY tool/catalog_ingestion/requirements.txt /app/requirements.txt
RUN pip install --no-cache-dir -r /app/requirements.txt

COPY tool/__init__.py /app/tool/__init__.py
COPY tool/catalog_ingestion/__init__.py /app/tool/catalog_ingestion/__init__.py
COPY tool/catalog_ingestion/catalog_api.py /app/tool/catalog_ingestion/catalog_api.py

RUN useradd --system --uid 10001 --create-home aurel \
    && chown -R aurel:aurel /app
USER 10001:10001

EXPOSE 8080
CMD ["uvicorn", "tool.catalog_ingestion.catalog_api:app", "--host", "0.0.0.0", "--port", "8080", "--workers", "2"]
