import { expect, test } from "bun:test";
import { formatLargeFile } from "./Settings.tsx";

test("formatLargeFile displays binary GiB/MiB sizes as human GB/MB", () => {
  expect(formatLargeFile("1GiB")).toBe("1 GB");
  expect(formatLargeFile("2GiB")).toBe("2 GB");
  expect(formatLargeFile("500MiB")).toBe("500 MB");
  expect(formatLargeFile("1.5 GiB")).toBe("1.5 GB");
  expect(formatLargeFile("500MB")).toBe("500 MB");
  expect(formatLargeFile("100KiB")).toBe("100 kB");
  expect(formatLargeFile("1000000")).toBe("1000000");
});
