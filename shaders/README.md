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
  -o shaders/<name>.frag.qsb shaders/<name>.frag
```
