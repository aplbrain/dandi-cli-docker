#!/usr/bin/env sh
set -eu

# Accept the existing Docker environment variables as well as the parameter
# names used in app.yml. Pennsieve runtime versions have used both uppercase
# environment variables and PARAM_<NAME> for declared parameters.
ACTION="${DANDI_ACTION:-${ACTION:-${PARAM_ACTION:-${action:-}}}}"
OUTPUT_DIR="${OUTPUT_DIR:-${PARAM_OUTPUT_DIR:-${output_dir:-/output}}}"
INPUT_DIR="${INPUT_DIR:-${PARAM_INPUT_DIR:-${input_dir:-/input}}}"
UPLOAD_WORK_DIR="${UPLOAD_WORK_DIR:-${PARAM_UPLOAD_WORK_DIR:-${upload_work_dir:-/work}}}"
DATASET_ID="${DATASET_ID:-${DANDISET_ID:-${PARAM_DATASET_ID:-${dataset_id:-}}}}"
DANDI_INSTANCE="${DANDI_INSTANCE:-${PARAM_DANDI_INSTANCE:-${dandi_instance:-ember-dandi}}}"
DANDI_URL="${DANDI_URL:-${PARAM_DANDI_URL:-${dandi_url:-}}}"
DANDI_API_KEY="${DANDI_API_KEY:-${PARAM_DANDI_API_KEY:-${dandi_api_key:-}}}"
DANDISET_URL="${DANDISET_URL:-${PARAM_DANDISET_URL:-${dandiset_url:-}}}"
PRESERVE_TREE="${DANDI_PRESERVE_TREE:-${PARAM_PRESERVE_TREE:-${preserve_tree:-false}}}"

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

# DANDI CLI reads credentials from an instance-specific environment variable
# (for example, EMBER_DANDI_API_KEY). Make an optional token available for
# authenticated downloads as well as uploads; only uploads require one.
instance_api_key_env="$(api_key_env_name "$DANDI_INSTANCE")"
if [ -n "$DANDI_API_KEY" ]; then
    export "$instance_api_key_env=$DANDI_API_KEY"
fi
eval "instance_api_key=\${$instance_api_key_env:-}"
# Name only, never the token.
if [ -n "$instance_api_key" ]; then
    echo "DANDI API key: from $instance_api_key_env"
else
    echo "DANDI API key: none (public data only)"
fi

case "$ACTION" in
    download)
        if [ -z "${DANDI_URL:-}" ]; then
            die "DANDI_URL is required for downloads"
        fi
        set -- download
        case "$PRESERVE_TREE" in
            true|1|yes) set -- "$@" --preserve-tree ;;
            false|0|no) ;;
            *) die "preserve_tree must be true or false" ;;
        esac
        # Several URLs may be given, separated by spaces or new lines. Split
        # them without expanding * or ? (URLs often contain ?location=).
        set -f
        # shellcheck disable=SC2086
        set -- "$@" $DANDI_URL
        set +f
        mkdir -p "$OUTPUT_DIR"
        cd "$OUTPUT_DIR"
        echo "Running: dandi $*"
        # No terminal input: if the archive needs a key and none was given,
        # dandi fails at once instead of waiting at its key prompt.
        status=0
        dandi "$@" </dev/null || status=$?
        if [ "$status" -ne 0 ]; then
            if [ -z "$instance_api_key" ]; then
                echo "ERROR: dandi download failed. If the Dandiset needs a login, set dandi_api_key (or $instance_api_key_env)." >&2
            fi
            exit "$status"
        fi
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
