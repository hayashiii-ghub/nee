# nee

User guidance belongs in `README.md`; repository procedures belong here. Keep both minimal; ask before adding other documentation.

## Development

- `Sources/Nee` is the app. `Dictation.swift` holds the hold/tap rules and is the part covered by `Tests/NeeTests`. Source builds require Xcode and macOS 26+.
- The speech engine is CrispASR, run as a child process from `Contents/Helpers` and reached over `127.0.0.1:8793`. `make engine` downloads the pinned release into `vendor/` and a model into `~/Library/Application Support/nee/models`. The engine release and both models are pinned with checksums in `script/fetch_engine.sh`; change a version and its checksum together, and keep the model link in `README.md` on the same revision. The app loads the first `.gguf` in that folder, so keep one model there.
- `make check` runs the tests and syntax-checks the scripts. `make run` builds and opens `dist/nee.app`; `make install` also replaces `/Applications/nee.app`. Both stop any running copy first.
- Builds are ad-hoc signed. macOS may ask for Microphone and Accessibility again after a rebuild.
- Preserve identity `work.hayashigoto.nee`. The pill must never become the key window or activate the app; the dictated text is pasted into whichever app has focus.
- `Assets/nee.icon` follows the cc: icon: the same fills and layer treatment. The icon and menu bar template match the default pill outline with a narrow central slot.
- Do not edit generated `.build/`, `dist/`, or `vendor/`.
