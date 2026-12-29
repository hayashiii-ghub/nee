# nee.

Keep user instructions in `README.md` and repository rules here. Ask before adding other documentation. Keep `LICENSE` and `THIRD_PARTY_NOTICES.md` in the app. Do not edit generated `.build/`, `dist/`, `vendor/` or `site/.cloudflare/`.

## App

- Keep `work.hayashigoto.nee`, `nee.app`, the executable and the model path stable. Finder gets `nee.` from the localized display name. Keep the unlocalized display name aligned with the filename.
- The pill must never activate the app or become key. Keep the hold/tap behavior in `Dictation.swift`, the menu bar states and the site demo in sync. Center the mouth at 65% of the app icon and favicon height. The app and site share `site/public/nee/nee-wordmark.svg`.
- Pin the CrispASR version and archive checksum together in `script/engine_version.sh`. Pin model revisions and checksums in `script/fetch_engine.sh` and match the full model link in the README. Run `make engine` after changing versions. Default to Nano on first setup. The helper on `127.0.0.1:8793` uses the saved filename in `~/Library/Application Support/nee/models`, falling back to the first sorted `.gguf` if unavailable.
- Keep dictation model URLs, sizes and checksums in `ModelInstaller.swift` aligned with `script/fetch_engine.sh`. Keep dictation models, recordings and other reader assets out of the bundle.
- All builds ship the three offline Japanese voices (nee, nene, neo) in `Assets/Chibi/`. Keep checksums in `script/build_and_run.sh` and third-party notices in sync. Rebuild the runtime with `script/prepare_chibi.sh` when `script/chibi.js` changes. Verify the archive with the shipped assets, not local development paths.
- `make run` and `make install` stop running copies. Without the login Keychain certificate `nee Code Signing`, these builds fall back to ad-hoc signing and macOS grants can reset. Preserve the certificate and never log or export private keys.

## AI Tools

- Bundle `skills/nee-speak/SKILL.md` and the four marks with the app. Each setup owns only its skill and receipt. Preserve custom files, links, hooks, permissions, other clients and existing CLI links. Never enable speech globally.
- Use the selected app's executable, e.g. `/Applications/nee.app/Contents/MacOS/nee ai-tools check codex`. Clients are `codex`, `claude`, `grok` and `antigravity`. Use `setup` or `disconnect` only on request. Check again and start a new chat. Installed files alone do not confirm agent invocation.
- Keep `speak --if-idle -` atomic on the main actor. Preserve replacement for ordinary `speak`. Test setup with a temporary home and playback at zero volume.

## Development

- Use Xcode on macOS 26+ and the Makefile. The UI is in English. Keep `Sources/Nee/Shared` identical to the hand-mirrored copies in cc: and ato?. Reuse the shared controls. Run `make check` for tests, script syntax and the comparison with a sibling cc: checkout.

## Site

- Use the README's Docker Compose `dev` service from the repo root. Keep Node and Bun aligned with the shared image. Do not edit generated files in `site/.cloudflare/` or `node_modules/`.
- Vite+ renders the initial English page from `site/src/document.ts` in development and at build time. Put bilingual copy in `copy.ts`, markup in `render.ts`, language selection in `language.ts`, and demo events in `client.ts`. Keep this repository independently buildable.
- Check both languages, language changes across tabs, mobile and desktop layouts, and preview controls. Stop the server afterward. Capture `/media/nee-og.html` at 1200×630 with local fonts for `site/public/nee/nee-og.png` if its design changes. Keep requirements, model size and shortcut consistent with the app.
- `bun run cf:check` targets the domainless `nee-site-preview` and `bun run cf:check:production` targets `nee-site` on `nee.shigoto.dev` only. Both are dry runs. Keep deployment settings in `site/cloudflare.config.ts` and production workers.dev disabled.
- Merge into `main` to publish. Workers Builds runs `bun run check && bun run test && bun run cf:build:production` in `site/`, then `node node_modules/cf/bin/cf deploy --prebuilt --mode production --worker nee-site`. Verify the build for the merged commit, DNS, HTTPS, live assets and interactions before reporting publication.
- Manual deployment needs approval. Run `docker compose run --rm dev node node_modules/cf/bin/cf` with `auth login --no-browser` if needed. Build the chosen mode explicitly. Builds overwrite `site/.cloudflare/output/v1/`. Verify `buildContext.mode` in `config.json` and `name` and `domains` in `workers/default/worker.config.json` before `deploy --prebuilt --mode <mode> --worker <name> --no-provision`. Confirm zone, DNS handover and HTTPS readiness before applying domains, including via `workers triggers deploy`. Preserve unrelated DNS, email records, app packaging and update feeds.

## Release

- `make package VERSION=vX.Y.Z` builds and checks the signed app without launching it. Use the existing Sparkle key in the login Keychain under `work.hayashigoto.nee`. Replacing it requires the owner's approval and breaks updates for existing installations.
- Publishing requires explicit approval. Attach `dist/nee-macos.dmg` (manual install), `dist/nee-macos.zip` (Sparkle) and `dist/appcast.xml` together to the GitHub release tagged at the tested commit. Verify all three downloads, the signature and the ZIP feed version. Mount the final DMG and check the arrow in Finder. Switch the README link and site installRelease pin to the published DMG with its actual tag, commit and SHA-256 together. Development builds default to 0.0.0 and do not enable automatic checks by default.
