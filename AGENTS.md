# nee.

Keep user instructions in `README.md` and repository rules here. Ask before adding other documentation. Keep `LICENSE` and `THIRD_PARTY_NOTICES.md` in the app. Do not edit generated `.build/`, `dist/`, `vendor/` or `site/.cloudflare/`.

## App

- Use Xcode on macOS 26+ and the Makefile. The UI is in English. Keep `Sources/Nee/Shared` identical to the hand-mirrored copies in cc: and ato?. Reuse the shared controls. Run `make check` for tests, script syntax and the comparison with a sibling cc: checkout.
- Keep `work.hayashigoto.nee`, `nee.app`, the executable and the model path stable. Finder gets `nee.` from the localized display name. Keep the unlocalized display name aligned with the filename.
- The pill must never activate the app or become key. Keep the hold/tap behavior in `Dictation.swift`, the menu bar states and the site demo in sync. Center the mouth at 65% of the app icon and favicon height. The app and site share `site/public/nee/nee-wordmark.svg`.
- Pin the CrispASR version and archive checksum together in `script/engine_version.sh`. Pin model revisions and checksums in `script/fetch_engine.sh` and match the full model link in the README. Run `make engine` after changing versions. The first sorted `.gguf` in `~/Library/Application Support/nee/models` is loaded by the bundled helper on `127.0.0.1:8793`.
- `make run` and `make install` stop running copies. Without the login Keychain certificate `nee Code Signing`, these builds fall back to ad-hoc signing and macOS grants can reset. Preserve the certificate and never log or export private keys.

## Site

- Run site commands in Docker from the repo root as shown in the README. Keep Node and Bun aligned with the shared image. Vite+ renders the page through `site/src/document.ts`. Edit bilingual copy in `copy.ts` and markup in `render.ts`. Keep requirements, model size and shortcut consistent with the app.
- Check both languages and preview controls at desktop and phone widths. Stop the server afterward. Capture `/media/nee-og.html` at 1200×630 for `site/public/nee/nee-og.png` when its design changes.
- `bun run cf:check` and `bun run cf:check:production` are dry runs. Keep deployment configuration in `site/cloudflare.config.ts`. Production uses only `nee.shigoto.dev`.
- Merge into `main` to publish. Workers Builds runs `bun run check && bun run test && bun run cf:build:production` in `site/`, then `node node_modules/cf/bin/cf deploy --prebuilt --mode production --worker nee-site`. Verify the build for the merged commit and the live site. A manual deploy needs the owner's approval and uses the same CLI in Docker.

## Release

- `make package VERSION=vX.Y.Z` builds and checks the signed app without launching it. Use the existing Sparkle key in the login Keychain under `work.hayashigoto.nee`. Replacing it requires the owner's approval and breaks updates for existing installations.
- Publishing requires explicit approval. Attach `dist/nee-macos.zip` and `dist/appcast.xml` together to the GitHub release tagged at the tested commit. Verify both latest download URLs, the signature and the feed version. Development builds default to 0.0.0 and do not enable automatic checks by default.
