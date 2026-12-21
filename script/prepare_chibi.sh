#!/usr/bin/env bash
set -euo pipefail

if [[ $# != 3 ]]; then
  echo "usage: bash script/prepare_chibi.sh MODEL_DIRECTORY CHIBI_RUNTIME_0.2.0 NEW_DIRECTORY" >&2
  exit 2
fi

models="$(cd "$1" && pwd -P)"
runtime="$(cd "$2" && pwd -P)"
mkdir "$3"
destination="$(cd "$3" && pwd -P)"
cd "$(dirname "$0")/.."
cp "$models"/{bright-110240-q4.gguf,yomi-int4.gguf,words.tsv} "$destination/"
cp "$runtime"/dist/{tts,yomi}/web/relaxed/chibi_*_bg.wasm "$runtime/LICENSE" "$destination/"
docker compose run --rm --no-deps -w /tmp/chibi \
  -v "$PWD/script/chibi.js:/tmp/chibi/chibi.js:ro" \
  -v "$runtime:/tmp/chibi/node_modules/chibi-runtime:ro" \
  -v "$destination:/out" dev \
  bun build chibi.js --target=browser --format=iife --outfile=/out/reader.js --minify-syntax
