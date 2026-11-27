#!/usr/bin/env python3
"""Validate the local build index and render its offline comparison page."""

import argparse
from html import escape
import json
import os
from pathlib import Path
import plistlib
import re
from urllib.parse import quote


ROOT = Path(__file__).resolve().parents[1]
DIST = ROOT / "dist"
CATALOG = DIST / "Compare Apps"
ARCHIVED = "04 Arşivdeki Native"
PAIRS = "05 Önce ve sonra"


def link(path, label):
    return f'<a href="{quote(path)}">{escape(label)}</a>'


def copy_path(path, label):
    path = escape(str(path))
    return f'<button type="button" data-path="{path}">{escape(label)}</button>'


def app_rows(index):
    rows = {}
    all_apps = index["comparison"] + [
        dict(row, group=ARCHIVED, family="Native") for row in index["retiredPrepared"]
    ]
    for row in all_apps:
        build = str(row["build"])
        if build in rows:
            raise ValueError(f"Duplicate build: {build}")
        shortcut = DIST / row["shortcut"]
        bundle = DIST / row["app"]
        if shortcut.parent != CATALOG / row["group"] or not shortcut.is_symlink():
            raise ValueError(f"Invalid shortcut: {shortcut}")
        if shortcut.resolve(strict=True) != bundle.resolve(strict=True):
            raise ValueError(f"Wrong bundle for {shortcut}")
        with (bundle / "Contents/Info.plist").open("rb") as info:
            fields = plistlib.load(info)
        if (
            fields["CFBundleVersion"] != build
            or fields["CFBundleShortVersionString"] != row["version"]
            or fields["CFBundlePackageType"] != "APPL"
        ):
            raise ValueError(f"Bundle metadata does not match the index: {bundle}")
        if not os.access(bundle / "Contents/MacOS" / fields["CFBundleExecutable"], os.X_OK):
            raise ValueError(f"Missing executable: {bundle}")
        rows[build] = row
    if {DIST / row["shortcut"] for row in rows.values()} != set(CATALOG.glob("*/*.app")):
        raise ValueError("Finder shortcuts do not match the index")
    return rows


def pair_folder(before, after):
    if any(not re.fullmatch(r"[0-9]+(?:\.[0-9]+)*", build) for build in (before, after)):
        raise ValueError(f"Invalid build numbers for Finder pair: {before}, {after}")
    return CATALOG / PAIRS / f"{before}-{after}"


def sync_pair_shortcuts(index, apps, check):
    folders = {}
    for pair in index["comparisons"]:
        before, after = str(pair["before"]), str(pair["after"])
        folder = pair_folder(before, after)
        folders[folder] = {
            folder / f'{prefix} · {Path(apps[build]["shortcut"]).name}': DIST / apps[build]["app"]
            for prefix, build in (("Önce", before), ("Sonra", after))
        }

    for folder in (CATALOG / PAIRS, *folders):
        if folder.is_symlink() or (folder.exists() and not folder.is_dir()):
            raise ValueError(f"Cannot use as a Finder pair folder: {folder}")
    for folder, shortcuts in folders.items():
        for shortcut in shortcuts:
            if shortcut.exists() and not shortcut.is_symlink():
                raise ValueError(f"Cannot replace an existing file with a shortcut: {shortcut}")
        if folder.exists() and set(folder.glob("*.app")) - shortcuts.keys():
            raise ValueError(f"Unexpected app in Finder pair: {folder}")
    for folder, shortcuts in folders.items():
        if not check:
            folder.mkdir(parents=True, exist_ok=True)
        for shortcut, bundle in shortcuts.items():
            target = os.path.relpath(bundle, folder)
            if shortcut.is_symlink() and os.readlink(shortcut) == target:
                continue
            if check:
                raise ValueError(f"Finder pair shortcut needs regeneration: {shortcut}")
            if shortcut.is_symlink():
                shortcut.unlink()
            shortcut.symlink_to(target, target_is_directory=True)


def pair_rows(pairs, apps):
    rows = []
    for pair in pairs:
        name = pair["name"]
        before, after = str(pair["before"]), str(pair["after"])
        earlier, later = apps[before], apps[after]
        gallery, evidence = pair.get("gallery"), pair.get("evidence")
        for path in filter(None, (gallery, evidence)):
            target = (CATALOG / path).resolve(strict=True)
            if not target.is_relative_to(ROOT):
                raise ValueError(f"Comparison link is outside the checkout: {path}")
        if gallery is None and evidence and evidence.endswith(".html"):
            gallery, evidence = evidence, None
        if gallery is None:
            folder = DIST / "native" / "Comparisons" / f"{before}-{after}"
            pages = list(folder.glob("*.html"))
            if len(pages) == 1:
                gallery = os.path.relpath(pages[0], CATALOG)

        context = escape(pair["context"])
        before_label = f'{earlier["family"]} {earlier["version"]} ({before})'
        after_label = f'{later["family"]} {later["version"]} ({after})'
        search = escape(f'{before_label} {after_label} {before}-{after}')
        references = []
        if gallery:
            references.append(link(gallery, "Karşılaştırmayı aç"))
        if evidence:
            label = "QA kaydı" if evidence.endswith(".md") else "Kayıt dosyaları"
            references.append(link(evidence, label))
        rows.append(f"""
<li data-search="{search}">
  <div><strong>{escape(name)}</strong><p class="version">{escape(before_label)} → {escape(after_label)}</p>
    <p>{context}</p></div>
  <div class="actions">
    <div aria-label="Finder kısayolları">
      {copy_path(pair_folder(before, after), f'{before} → {after} · Finder klasörü')}
    </div>
    <div>{' '.join(references)}</div>
  </div>
</li>""")
    return "".join(rows)


def app_sections(apps):
    sections = []
    groups = sorted({row["group"] for row in apps.values()})
    for group in groups:
        builds = [(build, row) for build, row in apps.items() if row["group"] == group]
        rows = []
        for build, row in reversed(builds):
            version = escape(row["version"])
            label = f"{version} · {escape(build)}" if row["version"] != build else version
            rows.append(f"""
<li data-search="{escape(group)}">
  <div><strong>{escape(row['family'])} <span class="version">{label}</span></strong>
    <p>{escape(row['reason'])}</p></div>
  {copy_path(DIST / row["shortcut"], "Kısayol yolu")}
</li>""")
        visible = " open" if group != ARCHIVED else ""
        sections.append(f"""
<details{visible}>
  <summary>{escape(group[3:])} <span>{len(rows)}</span></summary>
  <ul class="items">{''.join(rows)}
  </ul>
</details>""")
    return "".join(sections)


def render(index, apps):
    archive = Path(index["archive"])
    for filename in ("README.md", "builds.json"):
        if not (archive / filename).is_file():
            raise ValueError(f"Missing archive reference: {archive / filename}")
    archive_note = link(
        os.path.relpath(archive / "README.md", CATALOG), "Geri yükleme rehberi"
    )
    archive_index = link(os.path.relpath(archive / "builds.json", CATALOG), "Arşiv indeksi")
    design_pairs = [pair for pair in index["comparisons"] if pair.get("designReference")]
    feature_pairs = [pair for pair in reversed(index["comparisons"]) if not pair.get("designReference")]
    design_section = f"""
<section id="designs" data-comparisons>
  <h2>Tasarım karşılaştırmaları</h2>
  <ul class="items">{pair_rows(design_pairs, apps)}</ul>
</section>""" if design_pairs else ""
    design_link = '<a href="#designs">Tasarım karşılaştırmaları</a>' if design_pairs else ""
    return f"""<!doctype html>
<html lang="tr"><head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>ebb · Sürüm karşılaştırmaları</title>
<style>
  :root {{ color-scheme: light dark; font: 16px/1.45 system-ui, sans-serif;
    --ink: #22202c; --muted: #5b5568; --rule: #ded9e6; --accent: #674283;
    --paper: #faf8fc; }}
  @media (prefers-color-scheme: dark) {{
    :root {{ --ink: #eeedf4; --muted: #b9b4c5; --rule: #3e3949; --accent: #d2abea;
      --paper: #17151d; }}
  }}
  body {{ margin: 0; color: var(--ink); background: var(--paper); }}
  main {{ max-width: 56rem; margin: auto; padding: clamp(1rem, 4vw, 3rem); }}
  header {{ border-bottom: 1px solid var(--rule); padding-bottom: 1.5rem; }}
  h1 {{ margin: 0; letter-spacing: -.04em; font-size: clamp(1.8rem,5vw,2.8rem); }}
  h2 {{ font-size: 1.32rem; margin: 1.75rem 0 .35rem; }}
  p {{ margin: .2rem 0; color: var(--muted); }}
  nav {{ display: flex; flex-wrap: wrap; gap: .6rem 1.25rem; margin: .9rem 0 1.2rem; }}
  a {{ color: var(--accent); text-underline-offset: .19em; }}
  label {{ display: block; font-weight: 600; margin-bottom: .25rem; }}
  input, button {{ font: inherit; color: inherit; }}
  input {{ box-sizing: border-box; width: 100%; max-width: 32rem; min-width: 0;
    padding: .55rem .65rem; border: 1px solid var(--rule); border-radius: .4rem; }}
  :focus-visible {{ outline: 2px solid var(--accent); outline-offset: 2px; }}
  ul {{ padding: 0; margin: 0; list-style: none; }}
  li {{ display: flex; align-items: center; justify-content: space-between;
    flex-wrap: wrap; gap: .65rem 1rem; border-bottom: 1px solid var(--rule); padding: .8rem 0; }}
  li > div:first-child {{ flex: 1 1 21rem; min-width: 0; }}
  li[hidden] {{ display: none; }}
  button {{ border: 1px solid var(--rule); border-radius: .4rem; cursor: pointer;
    padding: .28rem .55rem; background: none; }}
  button:hover {{ border-color: var(--accent); }}
  .actions {{ display: grid; gap: .4rem; }}
  .actions a {{ display: inline-block; margin-right: .65rem; }}
  summary {{ cursor: pointer; padding: .65rem 0; font-weight: 600; }}
  details {{ border-top: 1px solid var(--rule); }}
  summary span, .version {{ color: var(--muted); font-variant-numeric: tabular-nums; }}
  strong {{ overflow-wrap: anywhere; }}
  dialog {{ width: min(28rem, 80vw); color: var(--ink); border: 1px solid var(--rule);
    border-radius: .6rem; }}
  dialog form {{ margin-top: .8rem; }}
</style></head>
<body><main>
<header>
  <h1>ebb sürüm karşılaştırmaları</h1>
  <p>Aynı veri, pencere boyutu ve görünümle karşılaştır. Her çiftin iki uygulaması Finder’da aynı klasörde.</p>
  <p>Build değiştirirken ebb’den tamamen çık ve About ebb’den açılan build’i kontrol et.</p>
  <nav aria-label="Katalog">
    {design_link}
    <a href="#comparisons">Ekran ve işlem çiftleri</a>
    <a href="#builds">Uygulama paketleri</a>
    <a href="#archive">Sıkıştırılmış arşiv</a>
  </nav>
  <label for="query">Ekran, özellik veya build ara</label>
  <input id="query" type="search" placeholder="Örn. Browse, 729–730, 0.8.484">
  <p id="result" role="status"></p>
  <noscript><p>Uygulama kısayolları Finder’da bu dosyanın yanındaki klasörlerde.</p></noscript>
</header>
{design_section}
<section id="comparisons" data-comparisons>
  <h2>Ekran ve işlem çiftleri</h2>
  <ul class="items">{pair_rows(feature_pairs, apps)}
  </ul>
</section>
<section id="builds">
  <h2>Uygulama paketleri</h2>
  {app_sections(apps)}
</section>
<section id="archive">
  <h2>Sıkıştırılmış arşiv</h2>
  <p>{int(index["preparedArchived"])} eski paket. Tek bir sürümü geri çıkarmak için arşiv indeksine bak.</p>
  <nav>{archive_index} {archive_note}</nav>
</section>
<dialog aria-labelledby="path-title">
  <h2 id="path-title">Finder yolu</h2>
  <p id="copy-feedback"></p>
  <input aria-label="Finder’daki tam yol" id="shortcut" readonly>
  <p>Finder’da ⌘⇧G’ye bas ve bu yolu yapıştır.</p>
  <form method="dialog"><button>Kapat</button></form>
</dialog>
</main>
<script>
  const query = document.querySelector("#query");
  const result = document.querySelector("#result");
  const normalize = (value) => value.toLocaleLowerCase("tr").normalize("NFD")
    .replace(/\\p{{M}}/gu, "").replaceAll("ı", "i").replace(/[–—]/g, "-");
  const rows = [...document.querySelectorAll("[data-search]")].map(row => [
    row, normalize(row.textContent + " " + row.dataset.search)
  ]);
  const groups = [...document.querySelectorAll("details")].map(group => [group, group.open]);
  const pairSections = [...document.querySelectorAll("[data-comparisons]")];
  let wasSearching = false;
  function filter() {{
    const terms = normalize(query.value.trim()).split(/\\s+/).filter(Boolean);
    let comparisons = 0;
    let builds = 0;
    for (const [row, searchable] of rows) {{
      row.hidden = !terms.every(term => searchable.includes(term));
      if (!row.hidden) {{
        if (row.closest("[data-comparisons]")) comparisons++;
        else builds++;
      }}
    }}
    for (const [group, initialOpen] of groups) {{
      group.hidden = !group.querySelector("li:not([hidden])");
      if (terms.length) group.open = !group.hidden;
      else if (wasSearching) group.open = initialOpen;
    }}
    for (const section of pairSections) {{
      section.hidden = terms.length > 0 && !section.querySelector("li:not([hidden])");
    }}
    wasSearching = terms.length > 0;
    result.textContent = `${{comparisons}} karşılaştırma · ${{builds}} paket`;
  }}
  query.addEventListener("input", filter);
  filter();

  const dialog = document.querySelector("dialog");
  const shortcut = document.querySelector("#shortcut");
  const feedback = document.querySelector("#copy-feedback");
  document.addEventListener("click", async event => {{
    const button = event.target.closest("button[data-path]");
    if (!button) return;
    shortcut.value = button.dataset.path;
    if (typeof dialog.showModal !== "function") {{
      window.prompt("Finder yolu", shortcut.value);
      return;
    }}
    feedback.textContent = "Seçili yolu ⌘C ile kopyalayabilirsin.";
    dialog.showModal();
    shortcut.select();
    try {{
      await navigator.clipboard.writeText(shortcut.value);
      feedback.textContent = "Finder yolu kopyalandı.";
    }} catch {{
      // Local pages can lack clipboard access. Keep the selected path available.
    }}
  }});
</script>
</body></html>
"""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Validate without writing files")
    arguments = parser.parse_args()
    try:
        index = json.loads((CATALOG / "index.json").read_text(encoding="utf-8"))
        apps = app_rows(index)
        page = render(index, apps)
        sync_pair_shortcuts(index, apps, arguments.check)
        destination = CATALOG / "Compare.html"
        if arguments.check:
            if not destination.is_file() or destination.read_text(encoding="utf-8") != page:
                raise ValueError("Compare.html needs regeneration")
        else:
            destination.write_text(page, encoding="utf-8")
    except (KeyError, OSError, ValueError) as error:
        parser.exit(1, f"{error}\n")
    print(f'{len(apps)} shortcuts and {len(index["comparisons"])} comparison pairs checked')


if __name__ == "__main__":
    main()
