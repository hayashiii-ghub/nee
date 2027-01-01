import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { existsSync, readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "vite-plus/test";
import { installRelease, shorts, siteCopy, voices } from "../src/copy.ts";
import { renderDocument } from "../src/document.ts";
import { agents, escapeHtml, menuBarMarks, renderPage } from "../src/render.ts";

const distRoot = join(import.meta.dirname, "../.cloudflare/output/v1/workers/default/assets");
const appAsset = (path: string) => readFileSync(join(import.meta.dirname, "../../Assets", path));
const repo = "https://github.com/hayashiii-ghub/nee";

test("uses the native mouth at 65% height without a favicon background", () => {
  const icon = appAsset("nee.icon/Assets/01-nee.svg").toString("utf8");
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

test("draws the menu bar and the AIs with the app's own marks", () => {
  for (const [state, file] of [
    ["idle", "MenuBarTemplate"],
    ["recording", "MenuBarRecordingTemplate"],
    ["transcribing", "MenuBarTranscribingTemplate"],
    ["reading", "MenuBarReadingTemplate"],
  ] as const) {
    const mark = appAsset(`${file}.svg`).toString("utf8");
    assert.ok(mark.includes(` d="${menuBarMarks[state]}"`), state);
  }
  for (const [id] of agents) {
    const mark = readFileSync(join(distRoot, `nee/agent-${id}.svg`));
    assert.ok(mark.equals(appAsset(`AgentMarks/${id}.svg`)), id);
  }
});

test("builds the nee site at the root with its social image and download link", () => {
  const html = readFileSync(join(distRoot, "index.html"), "utf8");
  const ogBytes = readFileSync(join(distRoot, "nee/nee-og.png"));
  assert.equal(ogBytes.subarray(0, 8).toString("hex"), "89504e470d0a1a0a");
  assert.deepEqual([ogBytes.readUInt32BE(16), ogBytes.readUInt32BE(20)], [1200, 630]);
  const ogHash = createHash("sha256").update(ogBytes).digest("hex").slice(0, 12);
  const ogURL = `https://nee.shigoto.dev/nee/nee-og.png?v=${ogHash}`;

  assert.ok(html.startsWith('<!DOCTYPE html>\n<html lang="en">'));
  assert.ok(html.includes(`<title>${escapeHtml(siteCopy.en.meta.title)}</title>`));
  assert.ok(html.includes('<meta name="color-scheme" content="light dark">'));
  for (const mode of ["light", "dark"])
    assert.ok(html.includes(`name="theme-color" media="(prefers-color-scheme: ${mode})"`));
  // The space stays between the two parts, so a narrow screen can break the title there.
  assert.ok(
    html.includes('<h1 id="nee-title"><span>Your AI says</span> <span>hey back.</span></h1>'),
  );
  assert.match(html, /property="og:url" content="https:\/\/nee\.shigoto\.dev\/"/);
  assert.ok(html.includes(`property="og:image" content="${ogURL}"`));
  assert.ok(html.includes(`name="twitter:image" content="${ogURL}"`));
  for (const { meta } of Object.values(siteCopy)) assert.ok(meta.imageAlt.includes(meta.cardTitle));
  const faviconHash = createHash("sha256")
    .update(readFileSync(join(distRoot, "nee/nee-favicon.svg")))
    .digest("hex")
    .slice(0, 12);
  assert.ok(
    html.includes(
      `<link rel="icon" href="/nee/nee-favicon.svg?v=${faviconHash}" type="image/svg+xml">`,
    ),
  );
  assert.ok(html.includes(`releases/latest/download/${installRelease.asset}`));
  assert.match(html, /isn’t notarized by Apple/);

  const scripts = [...html.matchAll(/<script type="module"(?: crossorigin)? src="([^"]+)"/g)].map(
    (match) => match[1]!,
  );
  const styles = [...html.matchAll(/<link rel="stylesheet"(?: crossorigin)? href="([^"]+)"/g)].map(
    (match) => match[1]!,
  );
  assert.equal(scripts.length, 1);
  assert.ok(styles.length > 0);
  const referenced = new Set<string>();
  const localized = readFileSync(join(distRoot, "ja/index.html"), "utf8");
  for (const match of (html + localized).matchAll(
    /(?:src|srcset|href|data-dark-href|content)="([^"]+)"/g,
  )) {
    const value = match[1]!;
    if (!value.startsWith("/") && !value.startsWith("https://nee.shigoto.dev/")) continue;
    const pathname = new URL(value, "https://nee.shigoto.dev").pathname;
    if (pathname !== "/") referenced.add(pathname);
  }
  const sheets = styles.map((style) => readFileSync(join(distRoot, style.slice(1)), "utf8"));
  for (const css of [html, localized, ...sheets]) {
    for (const match of css.matchAll(/url\(["']?(\/nee\/[^"')]+)["']?\)/g))
      referenced.add(match[1]!);
  }
  for (const path of referenced)
    assert.ok(existsSync(join(distRoot, path)), `Missing built asset: ${path}`);
  for (const file of readdirSync(join(distRoot, "nee")))
    assert.ok(referenced.has(`/nee/${file}`), `Unused asset: ${file}`);
});

const strings = (value: unknown): string[] =>
  typeof value === "string" ? [value] : Object.values(value as object).flatMap(strings);

for (const language of ["en", "ja"] as const) {
  test(`renders complete ${language} copy`, () => {
    const html = renderPage(language);
    const { meta, ...shown } = siteCopy[language];
    const text = html.replace(/<\/?(?:kbd|bdi|wbr|span|mark)\b[^>]*>/g, "");
    // The message for a voice that does not play comes from the script.
    for (const phrase of strings({ ...shown, voices: shown.voices.group }))
      assert.ok(text.includes(escapeHtml(phrase.replaceAll("|", ""))), phrase);
    // The bars that mark line breaks in the copy never reach the page.
    assert.ok(!html.includes("|"));
    assert.match(html, new RegExp(`class="page" lang="${language}" data-page`));
    assert.match(html, /id="top"[^>]*>\s*<p class="heroLead">.+?<\/p>\s*<h1\b/);
    assert.equal(html.match(/<h1\b/g)?.length, 1);
    assert.equal(html.match(/<main\b/g)?.length, 1);
    assert.match(
      html,
      new RegExp(`aria-pressed="true" data-action="language" data-language="${language}"`),
    );
    const document = renderDocument(html, { styles: [], scripts: [] }, language);
    assert.ok(document.startsWith(`<!DOCTYPE html>\n<html lang="${language}">`));
    assert.ok(document.includes(`<title>${escapeHtml(meta.title)}</title>`));
    assert.ok(document.includes(`property="og:title" content="${escapeHtml(meta.title)}"`));
    assert.ok(
      document.includes(`<meta name="description" content="${escapeHtml(meta.description)}">`),
    );
  });

  test(`keeps the ${language} page to media, language, download and install controls`, () => {
    const html = renderPage(language);
    assert.doesNotMatch(
      html,
      /<button\b(?![^>]*(?:data-(?:action="language"|voice=|guide-|request=|dismiss-short\b|short-step=)|type="submit"))/,
    );
    // The header and the hero are the only ways in.
    assert.equal(
      html.split(`${repo}/releases/latest/download/${installRelease.asset}`).length - 1,
      2,
    );
    const footer = html.slice(html.indexOf("<footer"), html.indexOf("</footer>"));
    const { guide, licenses } = siteCopy[language];
    assert.deepEqual(
      Array.from(footer.matchAll(/<a href="([^"]+)">([^<]+)<\/a>/g), (match) => match.slice(1)),
      [
        [`${repo}#セットアップ`, guide],
        [repo, "GitHub"],
        [`${repo}/blob/main/THIRD_PARTY_NOTICES.md`, licenses],
      ],
    );
    for (const [, target] of html.matchAll(/href="#([^"]+)"/g))
      assert.equal(html.split(`id="${target}"`).length, 2, `Missing or duplicate target ${target}`);
  });

  test(`offers the ${language} Shorts newest first without loading YouTube before a click`, () => {
    const html = renderPage(language);
    const ids = ["F4xVVA0MWmI", "y1keomOQZgw"];
    assert.deepEqual(
      shorts.map((video) => video.id),
      ids,
    );
    assert.deepEqual(
      Array.from(
        html.matchAll(
          /class="shortLink" href="https:\/\/www.youtube.com\/shorts\/([\w-]+)" aria-haspopup="dialog" aria-controls="shortPlayer" data-layer="(\d+)"/g,
        ),
        (match) => match.slice(1),
      ),
      ids.map((id, i) => [id, String(i)]),
    );
    for (const video of shorts) {
      assert.ok(html.includes(`url('${video.poster}')`));
      assert.ok(html.includes(escapeHtml(video[language])));
      assert.ok(existsSync(join(distRoot, video.poster)));
    }
    assert.equal(html.match(/<dialog id="shortPlayer"/g)?.length, 1);
    assert.ok(
      html.includes(
        `href="https://www.youtube.com/shorts/${ids[0]}" target="_blank" rel="noopener noreferrer"`,
      ),
    );
    for (const step of [-1, 1]) {
      assert.equal(html.split(`data-short-step="${step}"`).length - 1, 2);
    }
    assert.doesNotMatch(html, /<iframe\b|src="https:\/\/(?:i\.ytimg|www\.youtube)/);
    assert.equal(html.match(/data-dismiss-short/g)?.length, 1);
    assert.equal(html.match(/class="shortOffer"/g)?.length, 1);
    assert.ok(html.includes(`data-dismiss-short aria-label="${siteCopy[language].short.dismiss}"`));
  });

  test(`plays the three voices of the ${language} page on demand`, () => {
    const html = renderPage(language);
    const start = html.indexOf('<div class="panel voices">');
    const panel = html.slice(start, html.indexOf('role="status"', start));
    assert.deepEqual([...voices], ["nee", "nene", "neo"]);
    for (const id of voices) {
      const label = escapeHtml(`${siteCopy[language].voices.play} ${id}`);
      const src = `/nee/voice-${id}.mp3`;
      assert.ok(panel.includes(`data-voice="${id}" aria-pressed="false" aria-label="${label}"`));
      assert.ok(panel.includes(`<audio preload="none" src="${src}">`));
      assert.ok(readFileSync(join(distRoot, src)).length > 0);
    }
    assert.equal(html.match(/<audio\b/g)?.length, 3 + agents.length);
    for (const [id] of agents) {
      const src = `/nee/summary-${id}.mp3`;
      assert.ok(html.includes(`<audio preload="none" data-summary="${id}" src="${src}">`));
      assert.ok(readFileSync(join(distRoot, src)).length > 0);
    }
    assert.doesNotMatch(html, /\bautoplay\b/);
    // The buttons work, so the picture around them is the only one not hidden from screen readers.
    assert.deepEqual(html.match(/<div class="art \w+" data-demo/g), [
      '<div class="art voicesArt" data-demo',
    ]);
  });

  test(`tells one ${language} task on a Mac screen that plays by itself`, () => {
    const { usage } = siteCopy[language];
    const html = renderPage(language);
    const start = html.indexOf('<section class="tour"');
    const tour = html.slice(start, html.indexOf("</section>", start)).replace(/>\s+</g, "><");
    // No step is set until the script runs, so without it the stage shows how the story ends.
    assert.ok(tour.startsWith('<section class="tour" aria-labelledby="usage-title">'));
    // Screen readers get the story in words; the screen itself shows it without them.
    const told = usage.steps.map((step) => `<li>${escapeHtml(step)}</li>`).join("");
    assert.ok(tour.includes(`<ol class="sr" role="list">${told}</ol>`));
    assert.ok(tour.includes('<div class="desk">'));
    assert.ok(tour.includes('<div class="windows" aria-hidden="true">'));
    assert.ok(
      tour.includes(
        `data-voice="summary" aria-pressed="false" aria-label="${escapeHtml(siteCopy[language].voices.sample)}"`,
      ),
    );
    // The AI's answer takes the place of three dots.
    assert.ok(
      tour.includes(
        `<p class="asked">${escapeHtml(usage.prompt)}</p><p class="typing"><i></i><i></i><i></i></p><p class="answer">${escapeHtml(usage.done)}</p>`,
      ),
    );
    // The AIs take turns in the menu bar, in the chat and in what the voice says; until then only
    // the first one shows.
    const names = [...tour.matchAll(/<b data-agent( hidden)?>(?:<[^>]+>)*([^<]+)/g)];
    const turns = (name: (agent: (typeof agents)[number]) => string) =>
      agents.map((agent, i) => [name(agent), i > 0]);
    assert.deepEqual(
      names.map(([, hidden, name]) => [name, Boolean(hidden)]),
      [
        ...turns(([, name]) => name),
        ...turns(([, name]) => name),
        ...turns(([, , kana]) => `ねえ、${kana}です。`),
      ],
    );
  });
}

test("escapes translated text, HTML attributes, and generated asset URLs", () => {
  assert.equal(escapeHtml("&<>\"'"), "&amp;&lt;&gt;&quot;&#x27;");
  const payload = '<img src=x onerror="alert(1)"> & "quoted"';
  const mutable = siteCopy.en as unknown as { home: string; heroTitle: readonly string[] };
  const previous = { home: mutable.home, heroTitle: mutable.heroTitle };
  try {
    mutable.home = payload;
    mutable.heroTitle = [payload];
    const html = renderPage("en");
    assert.ok(html.includes(`alt="${escapeHtml(payload)}"`));
    assert.ok(html.includes(`<h1 id="nee-title"><span>${escapeHtml(payload)}</span></h1>`));
    assert.ok(!html.includes(payload));
  } finally {
    mutable.home = previous.home;
    mutable.heroTitle = previous.heroTitle;
  }
  const document = renderDocument(
    "<main></main>",
    { scripts: ['/assets/a"><img>.js'], styles: ['/assets/a" onload="x.css'] },
    "en",
    { en: '/nee/a"><img>.png', ja: '/nee/b"><img>.png' },
    () => '/nee/a" onload="x.svg',
  );
  assert.ok(document.includes('src="/assets/a&quot;&gt;&lt;img&gt;.js"'));
  assert.ok(document.includes('href="/assets/a&quot; onload=&quot;x.css"'));
  assert.ok(document.includes('content="/nee/a&quot;&gt;&lt;img&gt;.png"'));
  assert.ok(document.includes('data-ja="/nee/b&quot;&gt;&lt;img&gt;.png"'));
  assert.ok(document.includes('href="/nee/a&quot; onload=&quot;x.svg"'));
});

test("uses the transparent header mark, a two-part title and named download actions", () => {
  for (const language of ["ja", "en"] as const) {
    const html = renderPage(language);
    const header = html.split("<header")[1]!.split("</header>")[0]!;
    const hero = html.split('<section class="hero"')[1]!.split("</section>")[0]!;
    assert.ok(header.includes('<a class="brand" href="#top">'));
    assert.ok(
      header.includes(
        `<img src="/nee/nee-favicon.svg" alt="${escapeHtml(siteCopy[language].home)}"`,
      ),
    );
    assert.doesNotMatch(header, /<picture|-icon(?:-dark)?\.webp/);
    assert.equal(hero.match(/<h1.*?<\/h1>/)?.[0].match(/<span>/g)?.length, 2);
    assert.doesNotMatch(hero, /<picture|<img/);
    for (const section of [header, hero]) {
      const download = section.split('data-launch="download"')[1]!.split("</a>")[0]!;
      assert.ok(download.includes(language === "ja" ? "nee.をダウンロード" : "Download nee."));
    }
  }
});

test("opens first-launch help from the last safety row", () => {
  for (const language of ["ja", "en"] as const) {
    const html = renderPage(language);
    const group = html.split('<ul class="group"')[1]!.split("</ul>")[0]!;
    const rows = group.split("<li").slice(1);
    assert.equal(rows.length, 4);
    const path = language === "ja" ? "/ja-jp/102445" : "/102445";
    assert.ok(
      rows[3]!.includes(
        `href="https://support.apple.com${path}" data-launch="guide" aria-haspopup="dialog"`,
      ),
    );
    assert.ok(rows[3]!.includes(escapeHtml(siteCopy[language].unblock)));
    assert.ok(rows[3]!.includes(escapeHtml(siteCopy[language].finePrint).replaceAll("|", "<wbr>")));
    assert.doesNotMatch(html.split("<footer")[1]!.split("</footer>")[0]!, /data-launch="guide"/);
  }
});

test("keeps the language between apps and links the current app back to the top", () => {
  for (const preview of [true, false]) {
    const suffix = preview ? "-site-preview.hayashigoto.workers.dev" : ".shigoto.dev";
    for (const language of ["ja", "en"] as const) {
      const html = renderPage(language, preview);
      const footer = html.slice(html.indexOf("<footer"), html.indexOf("</footer>"));
      const links = footer.slice(footer.indexOf('<nav class="related"'), footer.indexOf("</nav>"));
      assert.deepEqual(
        [...links.matchAll(/<a href="([^"]+)"/g)].map((m) => m[1]),
        ["cc", "ato", "nee"].map((id) =>
          id === "nee" ? "#top" : `https://${id}${suffix}/?lang=${language}`,
        ),
      );
      assert.match(links, /<a href="#top" aria-current="page">/);
      assert.equal(links.match(/<picture>/g)?.length, 3);
      assert.doesNotMatch(footer, /class="brand/);
    }
  }
});

test("serves the Japanese description and card without running client scripts", () => {
  const html = readFileSync(join(distRoot, "ja/index.html"), "utf8");
  const png = readFileSync(join(distRoot, "nee/nee-og-ja.png"));
  assert.deepEqual([png.readUInt32BE(16), png.readUInt32BE(20)], [1200, 630]);
  const hash = createHash("sha256").update(png).digest("hex").slice(0, 12);
  const image = `https://nee.shigoto.dev/nee/nee-og-ja.png?v=${hash}`;
  assert.ok(html.includes('<html lang="ja">'));
  assert.ok(html.includes('property="og:url" content="https://nee.shigoto.dev/?lang=ja"'));
  for (const key of ['property="og', 'name="twitter']) {
    assert.ok(html.includes(`${key}:image" content="${image}"`));
    assert.ok(
      html.includes(`${key}:description" content="${escapeHtml(siteCopy.ja.meta.description)}"`),
    );
    assert.ok(
      html.includes(`${key}:image:alt" content="${escapeHtml(siteCopy.ja.meta.imageAlt)}"`),
    );
  }
});

test("connects both published languages and identifies the app in search results", () => {
  const home = "https://nee.shigoto.dev/";
  const links = { en: home, ja: home + "?lang=ja", "x-default": home };
  const sitemap = readFileSync(join(distRoot, "sitemap.xml"), "utf8");
  assert.deepEqual(
    [...sitemap.matchAll(/<loc>(.*?)<\/loc>/g)].map((m) => m[1]),
    [home, links.ja],
  );
  for (const lang of ["en", "ja"] as const) {
    const html = readFileSync(
      join(distRoot, lang === "en" ? "index.html" : "ja/index.html"),
      "utf8",
    );
    const copy = siteCopy[lang];
    assert.ok(html.includes(`<title>${escapeHtml(copy.meta.title)}</title>`));
    assert.ok(copy.meta.title.includes("Mac") || copy.meta.title.includes("Finder"));
    assert.ok(copy.meta.title.startsWith("nee."));
    assert.ok(html.includes(`<link rel="canonical" href="${links[lang]}">`));
    for (const [locale, href] of Object.entries(links)) {
      assert.ok(html.includes(`<link rel="alternate" hreflang="${locale}" href="${href}">`));
    }
    const schema = html.match(/<script type="application\/ld\+json">(.+?)<\/script>/s);
    assert.ok(schema);
    assert.deepEqual(JSON.parse(schema[1]!), {
      "@context": "https://schema.org",
      "@type": "WebSite",
      name: "nee.",
      url: home,
    });
    assert.ok(
      copy.requirement.startsWith(lang === "ja" ? "無料 · macOS 26以降" : "Free · macOS 26+"),
    );
  }
});

test("keeps transparent browser icons separate from both opaque Home Screen icons", () => {
  const read = (path: string) => readFileSync(join(distRoot, path));
  const asset = (file: string) => read("nee/" + file);
  const version = (file: string) =>
    createHash("sha256").update(asset(file)).digest("hex").slice(0, 12);
  const tab = asset("favicon-32.png");
  assert.deepEqual([tab.readUInt32BE(16), tab.readUInt32BE(20), tab[25]], [32, 32, 6]);
  const light = "apple-touch-icon.png";
  const dark = "apple-touch-icon-dark.png";
  for (const file of [light, dark]) {
    const png = asset(file);
    assert.deepEqual([png.readUInt32BE(16), png.readUInt32BE(20), png[25]], [180, 180, 2]);
  }
  assert.notEqual(version(light), version(dark));
  for (const path of ["index.html", "ja/index.html"]) {
    const html = read(path).toString();
    assert.ok(
      html.includes(`rel="icon" href="/nee/favicon-32.png?v=${version("favicon-32.png")}"`),
    );
    const links = html.match(/<link rel="apple-touch-icon"[^>]*>/g);
    assert.equal(links?.length, 1);
    assert.ok(links?.[0]?.includes(`href="/nee/${light}?v=${version(light)}"`));
    assert.ok(links?.[0]?.includes(`data-dark-href="/nee/${dark}?v=${version(dark)}"`));
  }
});
