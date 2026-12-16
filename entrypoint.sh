#!/usr/bin/env sh
set -eu

# Pennsieve passes each app.yml parameter as an environment variable. Read
# NAME, then PARAM_NAME, so either way of passing it works.
param() {
    eval "value=\${$1:-}"
    if [ -z "$value" ]; then
        eval "value=\${PARAM_$1:-}"
    fi
    printf '%s' "${value:-$2}"
}

ACTION="$(param DANDI_ACTION "")"
DANDI_URL="$(param DANDI_URL "")"
DATASET_ID="$(param DATASET_ID "$(param DANDISET_ID "")")"
DANDI_INSTANCE="$(param DANDI_INSTANCE ember-dandi)"
DANDISET_URL="$(param DANDISET_URL "")"
PRESERVE_TREE="$(param DANDI_PRESERVE_TREE false)"
OUTPUT_DIR="${OUTPUT_DIR:-/output}"
INPUT_DIR="${INPUT_DIR:-/input}"
UPLOAD_WORK_DIR="${UPLOAD_WORK_DIR:-/work}"

usage() {
    cat >&2 <<'EOF'
Set one action:
  DANDI_ACTION=download
  DANDI_ACTION=upload

Download:
  DANDI_URL=<DANDI URL or identifier; several separated by spaces>
  OUTPUT_DIR=<download destination directory, default: /output>
  DANDI_PRESERVE_TREE=true    keep the Dandiset's folder layout for part of a Dandiset
  DANDI_API_KEY=<token>       needed for archives that require a login, such as EMBER

Upload:
  DATASET_ID=<DANDI/EMBER Dandiset identifier>
  INPUT_DIR=<source folder to organize, default: /input>
  DANDI_API_KEY=<token>

Optional:
  DANDISET_URL=https://dandi.emberarchive.org/dandiset/<DATASET_ID>/draft
  UPLOAD_WORK_DIR=/work
  DANDI_INSTANCE=ember-dandi
EOF
}

die() {
    echo "ERROR: $*" >&2
    usage
    exit 64
}

api_key_env_name() {
    printf '%s_API_KEY\n' "$1" | tr '[:lower:]' '[:upper:]' | tr '-' '_'
}

# dandi-cli reads an archive's key from <INSTANCE>_API_KEY, for example
# EMBER_DANDI_API_KEY. Copy DANDI_API_KEY there unless it is already set.
# Prints the variable's name, never its value.
use_api_key() {
    key_env="$(api_key_env_name "$DANDI_INSTANCE")"
    eval "current=\${$key_env:-}"
    if [ -z "$current" ] && [ -n "${DANDI_API_KEY:-}" ]; then
        export "$key_env=$DANDI_API_KEY"
        current="$DANDI_API_KEY"
    fi
    if [ -n "$current" ]; then
        echo "DANDI API key: from $key_env"
        has_key=1
    else
        echo "DANDI API key: none (public data only)"
        has_key=0
    fi
}

case "$ACTION" in
    download)
        if [ -z "$DANDI_URL" ]; then
            die "DANDI_URL is required for downloads"
        fi
        set -- download
        case "$PRESERVE_TREE" in
            true|1|yes) set -- "$@" --preserve-tree ;;
            false|0|no) ;;
            *) die "DANDI_PRESERVE_TREE must be true or false" ;;
        esac
        # Several URLs may be given, separated by spaces or new lines. Split
        # them without expanding * or ? (URLs often contain ?location=).
        set -f
        # shellcheck disable=SC2086
        set -- "$@" $DANDI_URL
        set +f
        mkdir -p "$OUTPUT_DIR"
        cd "$OUTPUT_DIR"
        use_api_key
        echo "Running: dandi $*"
        # No terminal input: if the archive needs a key and none was given,
        # dandi fails at once instead of waiting at its key prompt.
        status=0
        dandi "$@" </dev/null || status=$?
        if [ "$status" -ne 0 ]; then
            if [ "$has_key" -eq 0 ]; then
                echo "ERROR: dandi download failed. If the Dandiset needs a login, set DANDI_API_KEY (or $key_env)." >&2
            fi
            exit "$status"
        fi
        echo "Downloaded files: $(find . -type f | wc -l | tr -d ' ')"
        ;;
    upload)
        if [ -z "$DATASET_ID" ]; then
            die "DATASET_ID or DANDISET_ID is required for uploads"
        fi
        if [ -z "${DANDI_API_KEY:-}" ]; then
            die "DANDI_API_KEY is required for uploads"
        fi
        if [ ! -d "$INPUT_DIR" ]; then
            die "INPUT_DIR does not exist or is not a directory: $INPUT_DIR"
        fi

        use_api_key

        dandiset_url="${DANDISET_URL:-https://dandi.emberarchive.org/dandiset/$DATASET_ID/draft}"
        mkdir -p "$UPLOAD_WORK_DIR"
        cd "$UPLOAD_WORK_DIR"

        dandi download "$dandiset_url" </dev/null

        if [ -d "$DATASET_ID" ]; then
            cd "$DATASET_ID"
        else
            dandiset_yaml="$(find . -maxdepth 3 -name dandiset.yaml -type f | head -n 1 || true)"
            if [ -z "$dandiset_yaml" ]; then
                die "could not find downloaded dandiset.yaml for DATASET_ID=$DATASET_ID"
            fi
            cd "$(dirname "$dandiset_yaml")"
        fi

        dandi organize "$INPUT_DIR" -f dry
        dandi organize "$INPUT_DIR"
        dandi validate .
        exec dandi upload -i "$DANDI_INSTANCE"
        ;;
    *)
        die "DANDI_ACTION must be download or upload"
        ;;
esac
