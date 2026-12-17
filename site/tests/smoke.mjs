import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { fileURLToPath } from "node:url";
import { chromium } from "playwright-core";

const root = new URL("../public/", import.meta.url);
const headers = await readFile(new URL("_headers", root), "utf8");
const policy = headers.match(/^\s*Content-Security-Policy: (.+)$/m)?.[1];
assert.ok(policy, "Missing site content security policy");

const browser = await chromium.launch({ channel: "chrome" });
try {
  const page = await browser.newPage({ reducedMotion: "reduce" });
  page.setDefaultTimeout(5000);
  const errors = [];
  page.on("pageerror", error => errors.push(error.message));
  page.on("console", message => {
    if (message.type() === "error") errors.push(message.text());
  });
  await page.route("**/*", async route => {
    const url = new URL(route.request().url());
    if (url.origin !== "https://site.test") {
      errors.push("Unexpected request to " + url.origin);
      return route.abort();
    }
    const file = new URL(url.pathname === "/" ? "index.html" : "." + url.pathname, root);
    try {
      await route.fulfill({ path: fileURLToPath(file), headers: { "Content-Security-Policy": policy } });
    } catch {
      errors.push("Missing asset " + url.pathname);
      await route.abort();
    }
  });

  await page.goto("https://site.test");
  for (const width of [390, 1440]) {
    await page.setViewportSize({ width, height: 900 });
    await page.evaluate(async () => {
      await document.fonts.ready;
      await Promise.all(Array.from(document.images, image => image.decode()));
    });
    assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth),
      "Horizontal overflow at " + width);
  }

  const broken = await page.evaluate(() => Array.from(document.links)
    .filter(link => link.hash && link.origin === location.origin && !document.getElementById(link.hash.slice(1)))
    .map(link => link.hash));
  assert.deepEqual(broken, []);
  for (const view of await page.locator(".views a").all()) {
    await view.click();
    await page.waitForFunction(src => document.querySelector(".tour .screen img").src === src,
      await view.evaluate(link => link.href));
  }
  await page.locator(".tour .screen").click();
  const preview = page.getByRole("dialog");
  await preview.locator("img").waitFor();
  await page.keyboard.press("ArrowRight");
  const next = await page.locator("#finds .screen").evaluate(link => link.href);
  await page.waitForFunction(src => document.querySelector("dialog img")?.src === src, next);
  await page.keyboard.press("Escape");
  await preview.waitFor({ state: "hidden" });
  const task = page.locator(".questions details").last();
  await task.locator("summary").click();
  await task.locator("p").waitFor();
  assert.deepEqual(errors, []);
} finally {
  await browser.close();
}
