import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { existsSync, readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "vite-plus/test";
import { readingSample, siteCopy } from "../src/copy.ts";
import { renderDocument } from "../src/document.ts";
import { escapeHtml, renderPage } from "../src/render.ts";

const distRoot = join(import.meta.dirname, "../.cloudflare/output/v1/workers/default/assets");

test("uses the native mouth at 65% height without a favicon background", () => {
  const icon = readFileSync(
    join(import.meta.dirname, "../../Assets/nee.icon/Assets/01-nee.svg"),
    "utf8",
  );
  const favicon = readFileSync(join(distRoot, "nee/nee-favicon.svg"), "utf8");
  assert.doesNotMatch(favicon, /class="(?:tile|edge)"/);
  assert.deepEqual(favicon.match(/<(?:stop|rect)\b[^>]+>/g), icon.match(/<(?:stop|rect)\b[^>]+>/g));
  const box = favicon.match(/viewBox="([^"]+)"/);
  assert.ok(box);
  const [, top, , height] = box[1]!.split(" ").map(Number);
  const mouth = favicon.match(/<rect [^>]*y="([\d.]+)" [^>]*height="([\d.]+)"/);
  assert.ok(mouth);
  const center = Number(mouth[1]) + Number(mouth[2]) / 2;
  assert.ok(Math.abs((center - top!) / height! - 0.65) < 0.0001);
});

test("builds the nee site at the root with its social image and download link", () => {
  const html = readFileSync(join(distRoot, "index.html"), "utf8");
  const ogBytes = readFileSync(join(distRoot, "nee/nee-og.png"));
  assert.equal(ogBytes.subarray(0, 8).toString("hex"), "89504e470d0a1a0a");
  assert.deepEqual([ogBytes.readUInt32BE(16), ogBytes.readUInt32BE(20)], [1200, 630]);
  const ogHash = createHash("sha256").update(ogBytes).digest("hex").slice(0, 12);
  const ogURL = `https://nee.shigoto.dev/nee/nee-og.png?v=${ogHash}`;

  assert.ok(html.startsWith('<!DOCTYPE html>\n<html lang="en">'));
  assert.ok(html.includes("<title>nee.</title>"));
  assert.ok(html.includes('<meta name="color-scheme" content="light dark">'));
  for (const mode of ["light", "dark"])
    assert.ok(html.includes(`name="theme-color" media="(prefers-color-scheme: ${mode})"`));
  assert.match(html, /Give your Mac a\s+mouth/);
  assert.match(html, /class="voiceDemo" data-state="rest"/);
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
  const referenced = new Set<string>();
  for (const match of html.matchAll(/(?:src|href|content)="([^"]+)"/g)) {
    const value = match[1]!;
    if (!value.startsWith("/") && !value.startsWith("https://nee.shigoto.dev/")) continue;
    const pathname = new URL(value, "https://nee.shigoto.dev").pathname;
    if (pathname !== "/") referenced.add(pathname);
  }
  for (const style of styles) {
    const css = readFileSync(join(distRoot, style.slice(1)), "utf8");
    for (const match of css.matchAll(/url\(["']?(\/nee\/[^"')]+)["']?\)/g))
      referenced.add(match[1]!);
  }
  for (const path of referenced)
    assert.ok(existsSync(join(distRoot, path)), `Missing built asset: ${path}`);
  for (const file of readdirSync(join(distRoot, "nee")))
    assert.ok(referenced.has(`/nee/${file}`), `Unused asset: ${file}`);
});

for (const language of ["en", "ja"] as const) {
  test(`renders complete ${language} copy`, () => {
    const html = renderPage(language);
    const copy = siteCopy[language];
    assert.match(html, new RegExp(`class="page" lang="${language}" data-page`));
    assert.equal((html.match(/<h1\b/g) ?? []).length, 1);
    assert.equal((html.match(/<main\b/g) ?? []).length, 1);
    for (const text of [
      copy.heroTitle,
      ...copy.lead,
      copy.heroMeta,
      copy.installTitle,
      copy.modelTitle,
      copy.installNote,
      copy.modelNote,
      copy.voices.title,
      copy.guideLabel,
    ])
      assert.ok(html.includes(escapeHtml(text)), text);
    assert.match(
      html,
      new RegExp(`aria-pressed="true" data-action="language" data-language="${language}"`),
    );
    const document = renderDocument(html, { styles: [], scripts: [] }, language);
    assert.ok(document.startsWith(`<!DOCTYPE html>\n<html lang="${language}">`));
    assert.ok(document.includes("<title>nee.</title>"));
    assert.ok(document.includes('property="og:title" content="nee."'));
    assert.ok(document.includes('name="twitter:title" content="nee."'));
    assert.ok(copy.installTitle.includes("nee."));
    assert.ok(
      document.includes(`<meta name="description" content="${escapeHtml(copy.meta.description)}">`),
    );
  });

  test(`offers the pill and both shortcuts in the ${language} hero`, () => {
    const html = renderPage(language);
    const { demo } = siteCopy[language];
    const hero = html.slice(html.indexOf('<section class="hero"'), html.indexOf("</section>"));
    assert.equal((hero.match(/class="voiceDemo"/g) ?? []).length, 1);
    assert.ok(hero.includes(`data-action="demo" aria-label="${escapeHtml(demo.pill)}"`));
    assert.ok(hero.includes('data-action="shortcut" aria-keyshortcuts="Alt+N"'));
    assert.ok(hero.includes(escapeHtml(demo.shortcut)));
    assert.ok(hero.includes(escapeHtml(demo.hint)));
    assert.ok(hero.includes("<kbd>⌥</kbd><kbd>N</kbd>"));
    assert.ok(hero.includes('data-action="read" aria-keyshortcuts="Alt+Shift+N"'));
    assert.ok(hero.includes(escapeHtml(demo.readShortcut)));
    assert.ok(hero.includes(escapeHtml(demo.read)));
    assert.ok(hero.includes("<kbd>⌥</kbd><kbd>⇧</kbd><kbd>N</kbd>"));
    assert.ok(!hero.includes(escapeHtml(demo.sample)));
    assert.doesNotMatch(hero, /heroSubtitle|demo-privacy|demoPrivacy/);
    assert.ok(hero.includes('<p class="demoText" role="status"></p>'));
  });

  test(`groups three on-demand voices with the ${language} color controls`, () => {
    const html = renderPage(language);
    const options = html.slice(
      html.indexOf('class="demoOptions"'),
      html.indexOf('class="demoShortcuts"'),
    );
    assert.match(options, /class="swatches"/);
    assert.match(options, /class="samples" role="group"/);
    assert.equal(options.match(/<audio\b/g)?.length, 3);
    assert.equal(html.match(/<audio\b/g)?.length, 3);
    assert.doesNotMatch(html, /\bautoplay\b/);
    assert.ok(html.includes(`id="transcript" lang="ja" hidden>${escapeHtml(readingSample)}<`));
    assert.deepEqual(
      Array.from(options.matchAll(/data-voice="([^"]+)"/g), (match) => match[1]),
      ["nee", "nene", "neo"],
    );
    assert.doesNotMatch(html, /in development|開発中/);
    assert.match(html, /three Japanese voices|3つの声/);
    for (const id of ["nee", "nene", "neo"] as const) {
      assert.ok(html.includes(`data-action="sample" data-voice="${id}"`));
      assert.ok(html.includes(escapeHtml(siteCopy[language].voices[id])));
      const src = `/nee/voice-${id}.mp3`;
      assert.ok(html.includes(`<audio preload="none" src="${src}">`));
      assert.ok(readFileSync(join(distRoot, src)).length > 0);
    }
  });

  test(`recommends Nano and mentions switching models later in ${language} setup`, () => {
    const html = renderPage(language);
    const setup = html.slice(html.indexOf('<section id="install"'), html.indexOf("</main>"));
    const copy = siteCopy[language];
    assert.equal(html.match(/<section\b/g)?.length, 2);
    assert.equal(setup.match(/<li>/g)?.length, 2);
    assert.deepEqual(
      Array.from(setup.matchAll(/<h2>(.*?)<\/h2>/g), (match) => match[1]),
      [copy.installTitle, copy.modelTitle],
    );
    assert.equal(copy.modelTitle, language === "ja" ? "モデルを入れる" : "Install a model");
    assert.ok(html.includes("macOS 26+ · Apple Silicon"));
    assert.doesNotMatch(
      setup,
      /<a\b|<button\b|<details\b|<summary\b|GB|Standard|Lightweight|Status/,
    );
    assert.equal(setup.match(/Cohere Transcribe 2/g)?.length, 1);
    if (language === "ja") {
      assert.match(setup, /Cohere Transcribe 2 Nano がおすすめ/);
      assert.match(setup, /モデルは後から変更できます/);
      assert.match(setup, /読み上げだけなら不要/);
    } else {
      assert.match(setup, /recommend Cohere Transcribe 2 Nano/);
      assert.match(setup, /switch models later/);
      assert.match(setup, /Skip this step if you only want to listen/);
    }
    assert.doesNotMatch(html, /Irodori|irodori-|Mac標準の声|\.gguf|nee\/models/);
    const zip = "https://github.com/hayashiii-ghub/nee/releases/latest/download/nee-macos.zip";
    assert.ok(html.includes(`<a class="button" href="${zip}">`));
    assert.equal(html.split(zip).length - 1, 1);
  });

  test(`links to the ${language} setup guide only in the footer`, () => {
    const html = renderPage(language);
    const footer = html.slice(html.indexOf("<footer"));
    const repo = "https://github.com/hayashiii-ghub/nee";
    assert.deepEqual(
      Array.from(footer.matchAll(/<a href="([^"]+)">([^<]+)<\/a>/g), (match) => match.slice(1)),
      [
        [repo, "GitHub"],
        [`${repo}#セットアップ`, escapeHtml(siteCopy[language].guideLabel)],
      ],
    );
    assert.equal((html.match(/#セットアップ"/g) ?? []).length, 1);
  });

  test(`renders one selected pill color in the ${language} demo`, () => {
    const { colors, colorLabel } = siteCopy[language].demo;
    const html = renderPage(language);
    assert.ok(html.includes(`role="radiogroup" aria-label="${colorLabel}"`));
    const radios = [...html.matchAll(/<input type="radio" name="tint" value="(\w+)"[^>]*>/g)];
    assert.deepEqual(
      radios.map(([, value]) => value),
      ["blush", "rosePink", "rose", "mauve", "violet"],
    );
    assert.deepEqual(
      radios.filter(([tag]) => tag.includes(" checked")).map(([, value]) => value),
      ["rose"],
    );
    for (const [key, name] of Object.entries(colors)) {
      const selected = renderPage(language, key);
      assert.equal(selected.match(/ checked>/g)?.length, 1);
      assert.ok(selected.includes(`value="${key}" aria-label="${name}" title="${name}" checked>`));
    }
  });
}

test("escapes translated text, HTML attributes, and generated asset URLs", () => {
  assert.equal(escapeHtml("&<>\"'"), "&amp;&lt;&gt;&quot;&#x27;");
  const payload = '<img src=x onerror="alert(1)"> & "quoted"';
  const mutable = siteCopy.en as unknown as { home: string; heroTitle: string };
  const previous = { home: mutable.home, heroTitle: mutable.heroTitle };
  try {
    mutable.home = payload;
    mutable.heroTitle = payload;
    const html = renderPage("en");
    assert.ok(html.includes(`alt="${escapeHtml(payload)}"`));
    assert.ok(html.includes(`<h1 id="nee-title">${escapeHtml(payload)}</h1>`));
    assert.ok(!html.includes(payload));
  } finally {
    mutable.home = previous.home;
    mutable.heroTitle = previous.heroTitle;
  }
  const document = renderDocument(
    "<main></main>",
    { scripts: ['/assets/a"><img>.js'], styles: ['/assets/a" onload="x.css'] },
    "en",
    '/nee/a"><img>.png',
    '/nee/a" onload="x.svg',
  );
  assert.ok(document.includes('src="/assets/a&quot;&gt;&lt;img&gt;.js"'));
  assert.ok(document.includes('href="/assets/a&quot; onload=&quot;x.css"'));
  assert.ok(document.includes('content="/nee/a&quot;&gt;&lt;img&gt;.png"'));
  assert.ok(document.includes('href="/nee/a&quot; onload=&quot;x.svg"'));
});
