import { expect, test } from "bun:test";
import { Inbox } from "lucide-react";
import { renderToStaticMarkup } from "react-dom/server";
import { ApiError } from "#/api/client.ts";
import { Empty, Problem } from "./states.tsx";

test("Empty renders structured card with icon, title, text and action", () => {
  const html = renderToStaticMarkup(
    <Empty icon={Inbox} title="Nothing here" action={<button type="button">Reset</button>}>
      Try clearing the filter.
    </Empty>,
  );
  expect(html).toContain('class="empty card"');
  expect(html).toContain("empty-icon");
  expect(html).toContain("<h3>Nothing here</h3>");
  expect(html).toContain("Try clearing the filter.");
  expect(html).toContain("Reset");
});

test("Problem renders structured error card with retry and upgrade instructions", () => {
  const generic = renderToStaticMarkup(<Problem error={new Error("Connection lost")} onRetry={() => {}} />);
  expect(generic).toContain('role="alert"');
  expect(generic).toContain("<h3>Could not load this view</h3>");
  expect(generic).toContain("Connection lost");
  expect(generic).toContain("Try again");

  const upgrade = renderToStaticMarkup(<Problem error={new ApiError(404, "no such endpoint")} />);
  expect(upgrade).toContain("<h3>Update ebb on this Mac</h3>");
  expect(upgrade).toContain("brew upgrade ebb");
});
