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

# Pennsieve starts containers as a non-root user. DANDI creates logs and state
# below $HOME/.local, so keep all user-scoped locations under writable /tmp.
ENV HOME=/tmp \
    XDG_CACHE_HOME=/tmp/.cache \
    XDG_CONFIG_HOME=/tmp/.config \
    XDG_DATA_HOME=/tmp/.local/share \
    XDG_STATE_HOME=/tmp/.local/state

COPY entrypoint.sh /usr/local/bin/dandi-entrypoint
RUN chmod +x /usr/local/bin/dandi-entrypoint

WORKDIR /
ENTRYPOINT ["/usr/local/bin/dandi-entrypoint"]
