import { expect, test } from "bun:test";
import { renderToStaticMarkup } from "react-dom/server";
import { Check } from "./Check.tsx";

test("check renders consistent checkbox states", () => {
  const none = renderToStaticMarkup(<Check state="none" label="Pick item" onClick={() => {}} />);
  expect(none).toContain('data-state="none"');
  expect(none).toContain('type="checkbox"');
  expect(none).toContain('aria-label="Pick item"');
  expect(none).not.toContain("checked");

  const some = renderToStaticMarkup(<Check state="some" label="Pick group" onClick={() => {}} />);
  expect(some).toContain('data-state="some"');
  expect(some).toContain('aria-checked="mixed"');

  const all = renderToStaticMarkup(<Check state="all" label="Pick item" onClick={() => {}} />);
  expect(all).toContain('data-state="all"');
  expect(all).toContain("checked");
});
