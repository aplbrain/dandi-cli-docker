# dandi-cli-docker
Containerized DANDI CLI wrapper for downloading or uploading a file with
environment variable flags.

## Build

```bash
docker build -t dandi-cli-env .
```

The Dockerfile installs a temporary compiler toolchain because some platforms
do not have prebuilt wheels for all DANDI dependencies, such as `numcodecs`.

## Download

DANDI's documented download command is just `dandi download <url>`. This
container keeps that shape and passes `DANDI_URL` directly to the CLI.

```bash
docker run --rm \
  -e DANDI_ACTION=download \
  -e DANDI_URL="DANDI:000023" \
  -e OUTPUT_DIR=/output \
  -v "$PWD/data:/output" \
  dandi-cli-env
```

`DANDI_URL` can be a DANDI identifier, API URL, web URL, or `dandi://` URL that
the DANDI CLI supports. To download several in one step, separate them with
spaces (paths containing spaces are not supported in a list).

### Downloading from EMBER

EMBER-DANDI requires a login even to download, so pass an API key:

```bash
docker run --rm \
  -e DANDI_ACTION=download \
  -e DANDI_URL="dandi://ember-dandi/000475@draft/sourcedata/raw/crim13/" \
  -e DANDI_PRESERVE_TREE=true \
  -e DANDI_API_KEY="$DANDI_API_KEY" \
  -v "$PWD/data:/output" \
  dandi-cli-env
```

The entrypoint copies `DANDI_API_KEY` to the variable dandi-cli reads for the
archive in `DANDI_INSTANCE`, for example `EMBER_DANDI_API_KEY` for
`ember-dandi`. It prints the variable's name, never the key. Without a key, a
download that needs one fails at once with a hint instead of waiting at
dandi's key prompt.

### Folder layout

Downloading a whole Dandiset writes `<OUTPUT_DIR>/<Dandiset ID>/...`. For part
of a Dandiset, dandi drops the leading folders by default, so
`sourcedata/raw/crim13/` arrives as `crim13/...`. Set
`DANDI_PRESERVE_TREE=true` to keep the full layout,
`000475/sourcedata/raw/crim13/...`, so later workflow steps can use the same
paths either way.

## Use in a Pennsieve workflow

As the first step of a workflow, the download step's `downloaded_files` output
becomes the next step's input. For example, the SLEAP-NN training app
(`brain-bbqs/sleap-nn-pennsieve-train`) and track app
(`brain-bbqs/sleap-nn-pennsieve-track`) both take it as `input_data`:

```json
{"id": "train", "dependsOn": ["dandi-download"],
 "inputs": [{"from": "dandi-download", "output": "downloaded_files", "input": "input_data"}]}
```

Pennsieve passes parameters as environment variables; the entrypoint reads
each as `NAME` or `PARAM_NAME`. How a compute node passes a secret such as
`DANDI_API_KEY` to a step is not yet documented by Pennsieve.

## Upload

Upload mode follows the EMBER/DANDI staging flow: download the draft Dandiset,
organize files from `INPUT_DIR`, validate the staged Dandiset, then upload to
the `ember-dandi` instance.

```bash
docker run --rm \
  -e DANDI_ACTION=upload \
  -e DATASET_ID=000123 \
  -e DANDI_API_KEY="$DANDI_API_KEY" \
  -e INPUT_DIR=/input \
  -v "$PWD/source_folder:/input:ro" \
  dandi-cli-env
```

The upload command run inside the container is equivalent to:

```bash
dandi download "https://dandi.emberarchive.org/dandiset/<DATASET_ID>/draft"
cd "<DATASET_ID>"
dandi organize "$INPUT_DIR" -f dry
dandi organize "$INPUT_DIR"
dandi validate .
dandi upload -i ember-dandi
```

## Environment Variables

| Variable | Default | Description |
| --- | --- | --- |
| `DANDI_ACTION` | unset | Required. Must be `download` or `upload`. |
| `DANDI_URL` | unset | URL or identifier passed to `dandi download`. Required for downloads. |
| `DANDI_PRESERVE_TREE` | `false` | `true` keeps the Dandiset's folder layout when downloading part of it. |
| `OUTPUT_DIR` | `/output` | Directory where downloads are saved. |
| `DATASET_ID` | unset | Dandiset identifier used to download the draft Dandiset before upload. `DANDISET_ID` is also accepted. |
| `DANDISET_URL` | `https://dandi.emberarchive.org/dandiset/<DATASET_ID>/draft` | Draft Dandiset URL used during upload staging. |
| `INPUT_DIR` | `/input` | Mounted source folder passed to `dandi organize` during upload. |
| `UPLOAD_WORK_DIR` | `/work` | Temporary staging directory for the downloaded draft Dandiset. |
| `DANDI_API_KEY` | unset | DANDI API token. Required for uploads, and for downloads from archives that need a login, such as EMBER. The entrypoint maps this to the instance-specific variable, such as `EMBER_DANDI_API_KEY` for `ember-dandi`. |
| `DANDI_INSTANCE` | `ember-dandi` | Archive the API key is for, and the instance passed to `dandi upload -i`. |
