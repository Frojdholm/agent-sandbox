FROM debian:bookworm-slim

ARG UID
ARG GID

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    curl \
    git \
    ripgrep \
    fd-find \
    jq \
    less \
    procps \
    build-essential \
    && ln -s /usr/bin/fdfind /usr/local/bin/fd \
    && rm -rf /var/lib/apt/lists/*

COPY --from=ghcr.io/astral-sh/uv:latest /uv /uvx /usr/local/bin/
COPY --from=node:26-bookworm-slim /usr/local/ /usr/local/

RUN npm install -g --ignore-scripts @earendil-works/pi-coding-agent \
    && npm cache clean --force

RUN groupadd --gid ${GID} sandbox \
    && useradd --uid ${UID} --gid sandbox --create-home -s /bin/bash sandbox \
    && install -d -m 0775 -o sandbox -g sandbox /workspace

USER sandbox
ENV UV_PROJECT_ENVIRONMENT=/home/sandbox/.venv
WORKDIR /workspace
