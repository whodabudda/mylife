# Kardia EKG PDF extractor (proof of concept). Run via the "tools" profile:
#   docker compose -f docker/compose.yml run --rm ecg /data/<file>.pdf
FROM python:3.12-slim
RUN apt-get update -qq && apt-get install --no-install-recommends -y poppler-utils && \
    rm -rf /var/lib/apt/lists/* && \
    pip install --no-cache-dir neurokit2 numpy scipy pandas PyWavelets matplotlib
WORKDIR /app
ENTRYPOINT ["python", "-I", "/app/kardia_extract.py"]
