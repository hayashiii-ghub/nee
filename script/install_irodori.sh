#!/usr/bin/env bash
# Keep the optional Japanese reader separate from the dictation model and the app bundle.
set -euo pipefail

if [[ $# != 3 ]]; then
  echo "usage: bash script/install_irodori.sh SPEECH MODEL_GGUF VOICES_DIRECTORY" >&2
  exit 2
fi

destination="$HOME/Library/Application Support/nee/irodori"
if [[ -e "$destination" || -L "$destination" ]]; then
  echo "Already installed: $destination" >&2
  exit 1
fi
umask 077
mkdir -p "$(dirname "$destination")"
stage="$(mktemp -d "$destination.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
cp "$1" "$stage/speech"
cp -c "$2" "$stage/model.gguf"
for voice in male female bright; do
  cp "$3/$voice.voice.gguf" "$stage/"
done
(
  cd "$stage"
  shasum -a 256 -c <<'CHECKSUMS'
1b424bfe7c9dbbe95c0de713f41393d71ae6357924e5499b0d428ead656961a0  speech
33b87bec3b9bcc7d777b7ecdaebd2b987584883098e119949f9aaf40cb3ad25d  model.gguf
CHECKSUMS
  chmod 700 speech
  ./speech info model.gguf | sed -n '1p'
)
mv "$stage" "$destination"
trap - EXIT
echo "Installed: $destination"
