import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { existsSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "vite-plus/test";
import { siteCopy } from "../src/copy.ts";
import { renderDocument } from "../src/document.ts";
import {
  escapeHtml,
  pillTints,
  renderInteractivePreview,
  renderPage,
  type PreviewPhase,
} from "../src/render.ts";

const distRoot = join(import.meta.dirname, "../.cloudflare/output/v1/workers/default/assets");

test("builds the nee site at the root with its social image and download link", () => {
  const html = readFileSync(join(distRoot, "index.html"), "utf8");
  const ogBytes = readFileSync(join(distRoot, "nee/nee-og.png"));
  assert.equal(ogBytes.subarray(0, 8).toString("hex"), "89504e470d0a1a0a");
  assert.deepEqual([ogBytes.readUInt32BE(16), ogBytes.readUInt32BE(20)], [1200, 630]);
  const ogHash = createHash("sha256").update(ogBytes).digest("hex").slice(0, 12);
  const ogURL = `https://nee.shigoto.dev/nee/nee-og.png?v=${ogHash}`;

  assert.ok(html.startsWith('<!DOCTYPE html>\n<html lang="en">'));
  assert.match(html, /<title>nee<\/title>/);
  assert.match(html, /Give your Mac a mouth/);
  assert.match(html, /property="og:url" content="https:\/\/nee\.shigoto\.dev\/"/);
  assert.ok(html.includes(`property="og:image" content="${ogURL}"`));
  assert.ok(html.includes(`name="twitter:image" content="${ogURL}"`));
  const faviconHash = createHash("sha256")
    .update(readFileSync(join(distRoot, "nee/nee-favicon.svg")))
    .digest("hex")
    .slice(0, 12);
  assert.ok(
    html.includes(
      `<link rel="icon" href="/nee/nee-favicon.svg?v=${faviconHash}" type="image/svg+xml">`,
    ),
  );
  assert.match(html, /releases\/latest\/download\/nee-macos\.zip/);
  assert.match(html, /Not notarized by Apple/);

  const scripts = [...html.matchAll(/<script type="module"(?: crossorigin)? src="([^"]+)"/g)].map(
    (match) => match[1]!,
  );
  const styles = [...html.matchAll(/<link rel="stylesheet"(?: crossorigin)? href="([^"]+)"/g)].map(
    (match) => match[1]!,
  );
  assert.equal(scripts.length, 1);
  assert.ok(styles.length > 0);
  // Every local file the page or its styles point at was built.
  for (const match of html.matchAll(/(?:src|href|content)="([^"]+)"/g)) {
    const value = match[1]!;
    if (!value.startsWith("/") && !value.startsWith("https://nee.shigoto.dev/")) continue;
    const pathname = new URL(value, "https://nee.shigoto.dev").pathname;
    if (pathname !== "/")
      assert.ok(existsSync(join(distRoot, pathname.slice(1))), `Missing built asset: ${pathname}`);
  }
  for (const style of styles) {
    const css = readFileSync(join(distRoot, style.slice(1)), "utf8");
    for (const match of css.matchAll(/url\(["']?(\/nee\/[^"')]+)["']?\)/g))
      assert.ok(existsSync(join(distRoot, match[1]!.slice(1))), `Missing font/image: ${match[1]}`);
  }
});

for (const language of ["en", "ja"] as const) {
  test(`renders complete ${language} copy`, () => {
    const html = renderPage(language);
    const copy = siteCopy[language];
    assert.match(html, new RegExp(`class="page" lang="${language}" data-page`));
    assert.equal((html.match(/<h1\b/g) ?? []).length, 1);
    assert.equal((html.match(/<main\b/g) ?? []).length, 1);
    for (const text of [
      ...copy.heroTitle.flat(),
      ...copy.heroSubtitle,
      ...copy.flow.facts,
      copy.flow.tapNote,
      copy.installNote,
      copy.preview.demoNote,
    ])
      assert.ok(html.includes(escapeHtml(text)), text);
    assert.match(
      html,
      new RegExp(`aria-pressed="true" data-action="language" data-language="${language}"`),
    );
    const document = renderDocument(html, { styles: [], scripts: [] }, language);
    assert.ok(document.startsWith(`<!DOCTYPE html>\n<html lang="${language}">`));
    assert.ok(
      document.includes(`<meta name="description" content="${escapeHtml(copy.meta.description)}">`),
    );
  });

  for (const phase of ["waiting", "recording", "typed"] as const satisfies PreviewPhase[]) {
    test(`renders the ${language} preview while ${phase}`, () => {
      const html = renderInteractivePreview(language, { phase, tint: 4 });
      const copy = siteCopy[language].preview;
      assert.ok(html.includes(`style="--pill: ${pillTints[4]}"`));
      assert.equal(html.includes(escapeHtml(copy.sampleText)), phase === "typed");
      assert.equal(html.includes('class="pill" data-phase="recording"'), phase === "recording");
      assert.ok(
        html.includes(`aria-pressed="true" data-action="preview-phase" data-phase="${phase}"`),
      );
      assert.ok(html.includes('aria-pressed="true" data-action="preview-tint" data-tint="4"'));
      assert.equal((html.match(/aria-pressed="true"/g) ?? []).length, 2);
    });
  }
}

test("escapes translated text, HTML attributes, and generated asset URLs", () => {
  assert.equal(escapeHtml("&<>\"'"), "&amp;&lt;&gt;&quot;&#x27;");
  const payload = '<img src=x onerror="alert(1)"> & "quoted"';
  const mutable = siteCopy.en as unknown as { home: string; heroSubtitle: string[] };
  const previous = { home: mutable.home, heroSubtitle: mutable.heroSubtitle };
  try {
    mutable.home = payload;
    mutable.heroSubtitle = [payload];
    const html = renderPage("en");
    assert.ok(html.includes(`alt="${escapeHtml(payload)}"`));
    assert.ok(html.includes(`<span>${escapeHtml(payload)}</span>`));
    assert.ok(!html.includes(payload));
  } finally {
    mutable.home = previous.home;
    mutable.heroSubtitle = previous.heroSubtitle;
  }
  const document = renderDocument("<main></main>", {
    scripts: ['/assets/a"><img>.js'],
    styles: ['/assets/a" onload="x.css'],
  });
  assert.ok(document.includes('src="/assets/a&quot;&gt;&lt;img&gt;.js"'));
  assert.ok(document.includes('href="/assets/a&quot; onload=&quot;x.css"'));
});
