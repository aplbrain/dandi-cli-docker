FROM python:3.12-slim

# DANDI CLI release (github.com/dandi/dandi-cli). Pinned so rebuilds behave the same.
ARG DANDI_CLI_VERSION=0.85.0

RUN apt-get update \
    && apt-get install -y --no-install-recommends build-essential \
    && python -m pip install --upgrade pip setuptools wheel \
    && python -m pip install --no-cache-dir "dandi==${DANDI_CLI_VERSION}" \
    && apt-get purge -y --auto-remove build-essential \
    && rm -rf /var/lib/apt/lists/* \
    && mkdir -p /input /output /work

# dandi writes logs and caches under HOME; /tmp is writable for any user ID.
ENV HOME=/tmp XDG_CACHE_HOME=/tmp/.cache

COPY entrypoint.sh /usr/local/bin/dandi-entrypoint
RUN chmod +x /usr/local/bin/dandi-entrypoint

WORKDIR /
ENTRYPOINT ["/usr/local/bin/dandi-entrypoint"]
