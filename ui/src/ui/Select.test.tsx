import { expect, test } from "bun:test";
import { renderToStaticMarkup } from "react-dom/server";
import { Select } from "./Select.tsx";

test("select trigger renders selected label and listbox attributes", () => {
  const html = renderToStaticMarkup(
    <Select
      aria-label="From"
      value="s2"
      onChange={() => {}}
      options={[
        { value: "s1", label: "Nov 20, 10:00 AM", disabled: true },
        { value: "s2", label: "Nov 21, 12:44 AM" },
      ]}
    />,
  );
  expect(html).toContain('class="select ');
  expect(html).toContain('aria-haspopup="listbox"');
  expect(html).toContain('aria-expanded="false"');
  expect(html).toContain("Nov 21, 12:44 AM");
});
