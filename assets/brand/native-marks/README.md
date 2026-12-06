# Native auxiliary marks

These marks preserve the existing ebb icon's segmented rings and crescent/wave. They have transparent backgrounds and are auxiliary brand assets; the shipped app icon remains `ebb-spectrum.icns`.

- `ebb-mark-color`: flat color, no backplate. Used in the native navigation rail.
- `ebb-mark-template`: the full structure in one color, for larger monochrome placements.
- `ebb-crescent-template`: only the central crescent/wave. The menu bar uses this at 18 points because the full rings make the center too small at that size.

Each has a vector PDF and a 512-pixel PNG. Black template PNGs are transparent; a dark image viewer can make them appear empty. The native menu image is drawn directly as vectors with `NSImage.isTemplate = true`, so macOS supplies the appropriate light/dark tint and Retina resolution. No alternate app icons or icon picker are introduced.

Geometry lives in `macos/Sources/EbbDesktop/EbbBrandMark.swift`. The crescent uses the original intersecting circles and wave control points. Regenerate exports from the repository root:

```sh
swiftc -parse-as-library macos/Sources/EbbDesktop/EbbBrandMark.swift scripts/export-native-brand.swift -o /tmp/ebb-export-native-brand
/tmp/ebb-export-native-brand
```

The generated image study was used for direction only. These production marks are native vector artwork, without raster-generated edges or background remnants.
