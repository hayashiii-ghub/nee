#!/usr/bin/env bash
# Downloads the speech engine into vendor/ and a model into Application Support. Safe to rerun; existing files are kept.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENGINE_DIR="$ROOT_DIR/vendor/crispasr"
MODELS_DIR="$HOME/Library/Application Support/nee/models"

# Pinned so a changed upstream file cannot slip into the app unnoticed. Update a version and its checksum together.
CRISPASR_VERSION="v0.8.57"
CRISPASR_SHA256="b66466005a270ed7b1a2cb43c98e8815d6de74fbe0e9f4b735dc7a102494e02a"

# NEE_MODEL=nano fetches the 0.5 GB model for Macs with less memory.
case "${NEE_MODEL:-full}" in
  full)
    MODEL_REPO="cstr/cohere-transcribe-2.0-GGUF"
    MODEL_REVISION="2965d8452a2b9f951439f66bc287ec469a4118af"
    MODEL_FILE="cohere-transcribe-2-q8_0.gguf"
    MODEL_SHA256="4f9e7fa9b5af1f4f993d6984f2218ffa38502a8578dc821f99aecefbea561820" ;;
  nano)
    MODEL_REPO="cstr/cohere-transcribe-2.0-nano-GGUF"
    MODEL_REVISION="9a191d6b52e9f34aeb69411cb801c0ec4931f857"
    MODEL_FILE="cohere-transcribe-2-nano-q8_0.gguf"
    MODEL_SHA256="190d17c4cc5eb57cea55d4b8dae41ec1c033c6f7e8a7bd1efcd526d0cc4e9037" ;;
  *) echo "NEE_MODEL must be full or nano" >&2; exit 2 ;;
esac

if [[ ! -x "$ENGINE_DIR/crispasr" ]]; then
  work_dir="$(mktemp -d)"
  trap 'rm -rf "$work_dir"' EXIT
  curl -fL -o "$work_dir/crispasr.tar.gz" \
    "https://github.com/CrispStrobe/CrispASR/releases/download/$CRISPASR_VERSION/crispasr-macos-arm64.tar.gz"
  echo "$CRISPASR_SHA256  $work_dir/crispasr.tar.gz" | shasum -a 256 -c -
  mkdir -p "$ENGINE_DIR"
  tar -xzf "$work_dir/crispasr.tar.gz" -C "$ENGINE_DIR" --strip-components 1
fi

mkdir -p "$MODELS_DIR"
if ! compgen -G "$MODELS_DIR/*.gguf" >/dev/null; then
  curl -fL -o "$MODELS_DIR/$MODEL_FILE.part" "https://huggingface.co/$MODEL_REPO/resolve/$MODEL_REVISION/$MODEL_FILE"
  echo "$MODEL_SHA256  $MODELS_DIR/$MODEL_FILE.part" | shasum -a 256 -c -
  mv "$MODELS_DIR/$MODEL_FILE.part" "$MODELS_DIR/$MODEL_FILE"
fi

echo "engine: $ENGINE_DIR"
echo "model:  $(compgen -G "$MODELS_DIR/*.gguf")"
