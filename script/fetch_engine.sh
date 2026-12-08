#!/usr/bin/env bash
# Downloads the speech engine into vendor/ and a model into Application Support. Safe to rerun; existing files are kept.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENGINE_DIR="$ROOT_DIR/vendor/crispasr"
MODELS_DIR="$HOME/Library/Application Support/nee/models"

# Pinned so a changed upstream release cannot slip into the app unnoticed. Update both together.
CRISPASR_VERSION="v0.8.57"
CRISPASR_SHA256="b66466005a270ed7b1a2cb43c98e8815d6de74fbe0e9f4b735dc7a102494e02a"

# NEE_MODEL=nano fetches the 0.5 GB model for Macs with less memory.
case "${NEE_MODEL:-full}" in
  full) MODEL_REPO="cstr/cohere-transcribe-2.0-GGUF"; MODEL_FILE="cohere-transcribe-2-q8_0.gguf" ;;
  nano) MODEL_REPO="cstr/cohere-transcribe-2.0-nano-GGUF"; MODEL_FILE="cohere-transcribe-2-nano-q8_0.gguf" ;;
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
  curl -fL -o "$MODELS_DIR/$MODEL_FILE.part" "https://huggingface.co/$MODEL_REPO/resolve/main/$MODEL_FILE"
  mv "$MODELS_DIR/$MODEL_FILE.part" "$MODELS_DIR/$MODEL_FILE"
fi

echo "engine: $ENGINE_DIR"
echo "model:  $(compgen -G "$MODELS_DIR/*.gguf")"
