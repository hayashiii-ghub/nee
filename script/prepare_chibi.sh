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
cp "$runtime/LICENSE" "$destination/"
for part in tts yomi; do
  web="$runtime/dist/$part/web"
  # The offline reader shares one set of JS bindings between the two Wasm builds.
  cmp "$web/relaxed/chibi_$part.js" "$web/simd/chibi_$part.js"
  cp "$web/relaxed/chibi_${part}_bg.wasm" "$destination/"
  cp "$web/simd/chibi_${part}_bg.wasm" "$destination/chibi_${part}_simd.wasm"
done
docker compose run --rm --no-deps -T -w /tmp/chibi \
  -v "$PWD/script/chibi.js:/tmp/chibi/chibi.js:ro" \
  -v "$runtime:/tmp/chibi/node_modules/chibi-runtime:ro" \
  -v "$destination:/out" dev bash -eu <<'BUILD'
bun build chibi.js --target=browser --format=iife --outfile=/out/reader.js --minify-syntax \
  --banner='/*! Modified by hayashiii for nee. Bundled simulacra-inc/chibi-runtime 0.2.0 (Apache-2.0) with an offline WebKit entry point. See LICENSE. */'

python3 - <<'PY'
import hashlib
from pathlib import Path
import struct

model = Path("/out/bright-110240-q4.gguf")
data = model.read_bytes()
key = b"general.description"
notice = (b"Modified by hayashiii for nee. Fine-tuned simulacra-inc/chibi-tts "
          b"to add the Bright voice and applied 4-bit quantization.")
entry = struct.pack("<Q", len(key)) + key + struct.pack("<IQ", 8, len(notice)) + notice

# A whole number of 32-byte blocks keeps this GGUF's tensor offsets and padding intact.
if len(entry) % 32:
    raise SystemExit("The GGUF notice must preserve 32-byte alignment")
if not data.startswith(entry, 24):
    if hashlib.sha256(data).hexdigest() != "578c5767fe5e3e4b6c5b307f1082b93731ef93ccecec0bfbe16a62a9465e7469":
        raise SystemExit("Expected the original Bright Q4 export or the annotated model")
    count = struct.unpack_from("<Q", data, 16)[0]
    model.write_bytes(data[:16] + struct.pack("<Q", count + 1) + entry + data[24:])
PY
BUILD
