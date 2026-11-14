import type { DuplicateSelection, Group } from "#/api/types.gen.ts";

/** A group is known by its first copy's path, which stays the same while the result does. */
export const groupKey = (g: Group) => g.copies?.[0]?.path ?? "";

export const keptPath = (g: Group, preferred?: string) => g.copies?.find((copy) => copy.path === preferred)?.path ?? g.copies?.[0]?.path;

export function duplicateSelection(groups: Group[], picked: ReadonlySet<string>, keep: ReadonlyMap<string, string>, resultTime: string): DuplicateSelection {
  return { resultTime, keepPaths: groups.flatMap((group) => {
    if (!picked.has(groupKey(group)) || (group.copies?.length ?? 0) < 2) return [];
    const path = keptPath(group, keep.get(groupKey(group)));
    return path ? [path] : [];
  }) };
}

/**
 * The copies to move to the Trash: for every picked group, all copies but the
 * one to keep (the first, unless the person chose another). Never all of a group.
 */
export function extras(groups: Group[], picked: ReadonlySet<string>, keep: ReadonlyMap<string, string>) {
  const paths: string[] = [];
  let bytes = 0;
  for (const g of groups) {
    const copies = g.copies ?? [];
    const key = groupKey(g);
    if (!picked.has(key) || copies.length < 2) continue;
    const kept = keptPath(g, keep.get(key));
    copies.forEach((c) => {
      if (c.path !== kept) {
        paths.push(c.path);
        bytes += c.bytes;
      }
    });
  }
  return { paths, bytes };
}
