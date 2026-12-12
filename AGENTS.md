# nee

User guidance belongs in `README.md`; repository procedures belong here. Keep both minimal; ask before adding other documentation. Retain `LICENSE` and `THIRD_PARTY_NOTICES.md`; both are copied into the app.

## Development

- `Sources/Nee/Shared` (settings panel, footer, Sparkle user driver) is a copy of the files cc: and ato? mirror by hand in their own `Shared` folders. Keep every copy identical; `make check` compares against a cc: checkout when one sits beside this one. Build the dashboard from these parts instead of adding look-alikes. The interface is in English, as in those apps.
- `Sources/Nee` is the app. `Dictation.swift` holds the hold/tap rules and is the part covered by `Tests/NeeTests`. Source builds require Xcode and macOS 26+.
- The speech engine is CrispASR, run as a child process from `Contents/Helpers` and reached over `127.0.0.1:8793`. `make engine` downloads the pinned release into `vendor/` and a model into `~/Library/Application Support/nee/models`. The engine release and both models are pinned with checksums in `script/fetch_engine.sh`; change a version and its checksum together, and keep the model link in `README.md` on the same revision. The app loads the first `.gguf` in that folder, so keep one model there.
- `make check` runs the tests and syntax-checks the scripts. `make run` builds and opens `dist/nee.app`; `make install` also replaces `/Applications/nee.app`. Both stop any running copy first.
- Builds are signed with the self-signed certificate `nee Code Signing` from the login Keychain. It keeps the app's identity the same from build to build, so macOS keeps the Microphone and Accessibility grants across rebuilds and updates. Never export or log its private key. Without the certificate, `run` and `install` fall back to ad-hoc signing and the grants reset on every build; `package` refuses. A replacement certificate resets the grants once for everyone.
- Preserve identity `work.hayashigoto.nee`. The pill must never become the key window or activate the app; the dictated text is pasted into whichever app has focus.
- `Assets/nee.icon` follows the cc: icon: the same fills and layer treatment. The icon matches the default pill outline with a narrow central slot. The menu bar template (and the site's menu bar preview) draws the app icon in outline: a rounded frame with the pill low, where the icon has it.
- Do not edit generated `.build/`, `dist/`, `vendor/`, or `site/.cloudflare/`.

## Site

- `site/` is the static site, built the same way as the cc: site: Vite+ with a small plugin in `site/vite.config.ts` that renders `index.html` from `src/document.ts`. The words are in `src/copy.ts` (English and Japanese) and the markup in `src/render.ts`. Keep what it says about requirements, the shortcut, and the model size in step with `README.md`. The fonts and the desktop backdrop in `site/public/nee/` are the files the cc: site uses.
- Run it in Docker from the repository root (`compose.yaml`, image `dev-environment`): `docker compose run --rm dev bun install --frozen-lockfile`, `bun run check`, `bun run test` (builds first), and `docker compose run --rm --service-ports dev bun run dev` for `http://localhost:8797`. Stop the dev server when done. Check browser changes at desktop and phone widths, in both languages, with the preview controls.
- `site/media/nee-og.html` owns the 1200×630 social image: open it on the dev server, capture it at that size, and save it as `site/public/nee/nee-og.png`.
- `bun run cf:check` builds and dry-runs the domainless `nee-site-preview`; `cf:check:production` does the same for `nee-site` with `nee.shigoto.dev`. Neither publishes.
- `nee-site` serves `https://nee.shigoto.dev`. Workers Builds checks and publishes every push to `main` from `site/`: build `bun run check && bun run test && bun run cf:build:production`, deploy `node node_modules/cf/bin/cf deploy --prebuilt --mode production --worker nee-site`. Other branches do not publish. A manual deploy runs the same cf in Docker (`docker compose run --rm dev node node_modules/cf/bin/cf …`, login kept in the project's `home` volume) and needs the owner's approval. After a change reaches `main`, confirm the build and the live page before reporting it published.

## Release

- `make package VERSION=vX.Y.Z` builds a release into `dist/nee-macos.zip` and signs `dist/appcast.xml` with the Sparkle key in the login Keychain (account `work.hayashigoto.nee`). Never export or log that key; replacing it needs the owner's approval, because installed copies only accept updates signed with it. Packaging does not install or launch anything.
- The app reads `appcast.xml` from the latest GitHub release, so publish both files together under the tag `vX.Y.Z`. Publishing needs explicit approval.
- Development builds carry version 0.0.0 and do not check for updates on their own.
