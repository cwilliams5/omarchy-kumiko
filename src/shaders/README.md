# Icon shaders

Two small fragment shaders draw the icon looks (`AppIcon.qml`; the look comes
from `WorkspaceModel.js` `iconLook`). A faded icon is the item's opacity, not
a shader.

- `monochrome.frag`, the "plain" look: every visible pixel in the bar's text
  colour, with the icon's luminance as alpha between `minimumOpacity` and
  `maximumOpacity` (AppIcon passes 0.55 and 1.0), source alpha kept for
  edges and holes. From Konospaces.
- `tint.frag`, the "grayscale" and "theme" looks (from Transom): each pixel's
  brightness becomes a shade of `tint` (white, or the theme's accent), from
  `low` to `high`, so the icon keeps its detail.

Qt 6 loads the precompiled `.qsb` files. Regenerate one after editing its
source with `qsb` from Qt Shader Tools (no compiler is needed at runtime):

```sh
/usr/lib/qt6/bin/qsb --glsl '100 es,120,150' --hlsl 50 --msl 12 \
  -o src/shaders/<name>.frag.qsb src/shaders/<name>.frag
```

## Provenance

The `.qsb` files are built from the `.frag` sources here and nothing else:
rebuilding them gives the same bytes. Built with `qsb` from qt6-shadertools
6.12.0 (Arch's `qt6-shadertools 6.12.0-1`), with the command above:

| File | SHA-256 |
|---|---|
| `monochrome.frag.qsb` | `c9a0c236fe246c278266a8396b23a4d368441556893c315dd5fed7f564c3e846` |
| `tint.frag.qsb` | `5c221b478d023b5ab7543152db6b757b75d5690730add64c8de327530abf7838` |

`test_static.js` rebuilds both into a temporary folder and fails if either
differs from the file in the repo (it says SKIP where `qsb` isn't installed).
To check by hand:

```sh
for n in monochrome tint; do
  /usr/lib/qt6/bin/qsb --glsl '100 es,120,150' --hlsl 50 --msl 12 -o /tmp/$n.qsb src/shaders/$n.frag
  cmp /tmp/$n.qsb src/shaders/$n.frag.qsb && echo "$n: same"
done
```
