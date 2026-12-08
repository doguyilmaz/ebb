import { afterEach, expect, test } from "bun:test";
import { readFileSync } from "node:fs";
import { endSplash, hasSplash } from "./splash.ts";

const html = readFileSync(new URL("../../index.html", import.meta.url), "utf8");
const body = html.slice(html.indexOf("<body>"));

test("every script comes from a file, as the content security policy only allows those", () => {
  const scripts = [...html.matchAll(/<script\b([^>]*)>([\s\S]*?)<\/script>/g)];
  expect(scripts.length).toBeGreaterThan(0);
  for (const [, attrs, inner] of scripts) {
    expect(attrs).toMatch(/\bsrc="/);
    expect(inner.trim()).toBe("");
  }
});

test("the splash is painted before any script runs and stays outside what React replaces", () => {
  const splash = body.match(/<div id="splash"[^>]*>[\s\S]*?<\/div>/)?.[0] ?? "";
  expect(splash).not.toBe("");
  expect(splash.split(">")[0]).not.toMatch(/\shidden\b/);
  expect(splash).toMatch(/role="status"/);
  expect(splash).toMatch(/<img [^>]*alt=""/);
  expect(splash).toContain("ebb");
  // React empties #app when it first renders, which would put a new splash on screen.
  expect(body).toContain('<div id="app"></div>');
});

test("the splash uses the theme's colours, so it matches light, dark and a chosen theme", () => {
  const style = html.match(/<style>([\s\S]*?)<\/style>/)?.[1] ?? "";
  const rule = style.match(/\.splash \{([^}]*)\}/)?.[1] ?? "";
  expect(rule).toContain("background: var(--bg)");
  expect(rule).toContain("color: var(--text)");
  expect(rule).not.toMatch(/#[0-9a-f]{3,8}\b/i);
  const canvas = readFileSync(new URL("../styles/canvas.css", import.meta.url), "utf8");
  const compact = (css: string) => css.replace(/\/\*[\s\S]*?\*\//g, "").replace(/\s+/g, "");
  expect(compact(style)).toStartWith(compact(canvas));
  expect(style).toContain("html, body { background: var(--bg)");
});

test("the saved theme and canvas colours load before the app starts", () => {
  const themeAt = html.indexOf('<script src="/theme.js"></script>');
  const styleAt = html.indexOf("<style>");
  expect(themeAt).toBeGreaterThanOrEqual(0);
  expect(styleAt).toBeGreaterThan(themeAt);
  expect(styleAt).toBeLessThan(html.indexOf("<body>"));
  const tokens = readFileSync(new URL("../styles/tokens.css", import.meta.url), "utf8");
  expect(tokens).toStartWith('@import "./canvas.css";');
});

let savedDocument: PropertyDescriptor | undefined;

afterEach(() => {
  if (savedDocument) Object.defineProperty(globalThis, "document", savedDocument);
  else Reflect.deleteProperty(globalThis, "document");
  savedDocument = undefined;
});

test("hasSplash reflects whether #splash is still in the document across endSplash", () => {
  savedDocument = Object.getOwnPropertyDescriptor(globalThis, "document");
  expect(hasSplash()).toBe(false);
  let node: { remove: () => void } | null = {
    remove() {
      node = null;
    },
  };
  Object.defineProperty(globalThis, "document", {
    configurable: true,
    value: { getElementById: (id: string) => (id === "splash" ? node : null) },
  });
  expect(hasSplash()).toBe(true);
  endSplash();
  expect(hasSplash()).toBe(false);
});
