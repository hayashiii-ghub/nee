# nee

User guidance belongs in `README.md`; repository procedures belong here. Keep both minimal; ask before adding other documentation. Retain `LICENSE` and `THIRD_PARTY_NOTICES.md`; both are copied into the app.

## Development

- `Sources/Nee/Shared` (settings panel, footer, Sparkle user driver) is a copy of the files cc: and ato? mirror by hand in their own `Shared` folders. Keep every copy identical; `make check` compares against a cc: checkout when one sits beside this one. Build the dashboard from these parts instead of adding look-alikes. The interface is in English, as in those apps.
- `Sources/Nee` is the app. `Dictation.swift` holds the hold/tap rules and is the part covered by `Tests/NeeTests`. Source builds require Xcode and macOS 26+.
- The speech engine is CrispASR, run as a child process from `Contents/Helpers` and reached over `127.0.0.1:8793`. `make engine` downloads the pinned release into `vendor/` and a model into `~/Library/Application Support/nee/models`. The engine release and both models are pinned with checksums in `script/fetch_engine.sh`; change a version and its checksum together, and keep the model link in `README.md` on the same revision. The app loads the first `.gguf` in that folder, so keep one model there.
- `make check` runs the tests and syntax-checks the scripts. `make run` builds and opens `dist/nee.app`; `make install` also replaces `/Applications/nee.app`. Both stop any running copy first.
- Builds are ad-hoc signed. macOS may ask for Microphone and Accessibility again after a rebuild.
- Preserve identity `work.hayashigoto.nee`. The pill must never become the key window or activate the app; the dictated text is pasted into whichever app has focus.
- `Assets/nee.icon` follows the cc: icon: the same fills and layer treatment. The icon and menu bar template match the default pill outline with a narrow central slot.
- Do not edit generated `.build/`, `dist/`, or `vendor/`.


## Release

- `make package VERSION=vX.Y.Z` builds a release into `dist/nee-macos.zip` and signs `dist/appcast.xml` with the Sparkle key in the login Keychain (account `work.hayashigoto.nee`). Never export or log that key; replacing it needs the owner's approval, because installed copies only accept updates signed with it. Packaging does not install or launch anything.
- The app reads `appcast.xml` from the latest GitHub release, so publish both files together under the tag `vX.Y.Z`. Publishing needs explicit approval.
- Development builds carry version 0.0.0 and do not check for updates on their own.
