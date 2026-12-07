FROM python:3.11-slim

ARG ROBIN_REPO=https://github.com/apurvsinghgautam/robin.git
ARG ROBIN_REF=main

RUN DEBIAN_FRONTEND="noninteractive" apt-get update && \
    apt-get install -y --no-install-recommends \
      tor \
      socat \
      git \
      curl \
      build-essential \
      libssl-dev \
      libffi-dev \
      ca-certificates && \
    rm -rf /var/lib/apt/lists/*

RUN groupadd --gid 1000 robin && \
    useradd --uid 1000 --gid 1000 --create-home --home-dir /home/robin robin

ENV HOME=/home/robin \
    ROBIN_PATH=/opt/robin \
    ROBIN_INVESTIGATIONS_DIR=/app/investigations \
    ROBIN_CACHE_DIR=/home/robin/.robin \
    PYTHONUNBUFFERED=1

WORKDIR /app

RUN git clone --depth 1 --branch "${ROBIN_REF}" "${ROBIN_REPO}" /opt/robin && \
    pip install --no-cache-dir --upgrade pip && \
    pip install --no-cache-dir -r /opt/robin/requirements.txt

COPY requirements.txt /app/requirements.txt
RUN pip install --no-cache-dir -r /app/requirements.txt

COPY auth.py robin_bridge.py app.py entrypoint.sh /app/

RUN chmod +x /app/entrypoint.sh && \
    install -d -m 0700 -o robin -g robin /home/robin/.tor && \
    install -d -m 0700 -o robin -g robin /home/robin/.robin && \
    install -d -m 0755 -o robin -g robin /app/investigations && \
    chown -R robin:robin /app /opt/robin

EXPOSE 8000
USER robin
ENTRYPOINT ["/app/entrypoint.sh"]
