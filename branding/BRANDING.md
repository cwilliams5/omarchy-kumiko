# Kumiko branding

Picked (2026-11-24): **Shoji** in the **Matcha** palette, in `shoji/`. The
other logo, the palettes tried on it, and the name it was compared with are in
`alternatives/`.

## The name

- **Kumiko** (組子) is the Japanese woodworking craft of fitting small strips
  of wood into lattice patterns without nails. Kumiko does that to the screen:
  it fits windows into layouts, the grids and splits of a tiling desktop.
- **Kumi** (組) means to assemble, or a set. Kumiko's scenes are sets of apps
  assembled onto a workspace.
- Kumiko lattices fill shoji windows and *ranma*, the carved transom over a
  Japanese doorway. That makes it a cousin of Transom and Sash, two other
  Omarchy tools named after parts of a window.
- Sunlight through a kumiko screen falls as patterned light and shade, the
  feeling the Japanese word *komorebi* names for sunlight through leaves.

**Patterns.** Kumiko calls a saved workspace arrangement (its layout and
spacing, and the app in each place) a *pattern*. Kumiko craftsmen name their
patterns (*asanoha*, the hemp leaf; *goma*, the sesame seed): a pattern is a
named way of fitting the same small pieces together, and that's what a saved
workspace is, the same apps fitted the same way. Use "pattern" in the UI and
docs, never "scene", "profile" or "layout" for this.

Kumiko is a hard fork of Konospaces and deliberately not named like it.

**Other finalists:**
- **Gobo:** a stage-light stencil (the classic patterns are a window pane and a
  leaf breakup). Fun, but GoboLinux already uses the name, and its marks read
  as a dashboard button or a cookie.
- **Mullion, Muntin, Lintel:** window and door parts; good family fits, but
  each had only one or two layers.
- **Sunfleck, Noren:** an ecology word for a patch of forest sunlight, and the
  split curtain that names a Japanese shop. Noren is already an Omarchy
  plugin's name.

**Avoid in later renames:** Tatami (two tiling window managers), Shoji as the
name (ShojiWM), Lattice (Omalattice), Komorebi (the window manager).

## The logo

**Shoji:** a rounded frame cut by an uneven lattice: one bar down, a short
bar on each side at different heights, as shoji kumiko often run. The four
panes are a tiling layout; the top-right pane is lit, sun through paper. It
echoes all three layers (lattice, window, light) and reads at 16 px on the
bar. It is a sibling of Transom's window mark; the green keeps them apart.

**Alternatives:**
- **Lattice K** (`alternatives/lattice-k/`): a K of flat strips crossing like
  joinery, a speck of sun in the notch. The most distinctive, but thin at
  16 px, and the crossing can look like a mistake.
- **Gobo: Window, Gobo: Leaf** (`alternatives/naming-comparisons/`): the
  logos made to compare the two names.

## Voice

Plain and practical. Windows terms where they help (komorebi and YASB are
the Windows tools it answers). No hype, no emoji. "Kumiko" in sentences; the
lowercase wordmark only as a logo. Japanese words are used for their meaning,
explained once, never as decoration.

## Palette

| Role | Name | Hex |
|---|---|---|
| Background | Sumi (ink) | `#181A16` |
| Accent | Matcha | `#A3C46A` |
| Highlight | Hinoki (cypress) | `#D6B98E` |
| Text | Washi (paper) | `#F1EEE4` |
| Accent on light (the accent fades on white) | Koicha (thick matcha) | `#638A33` |

Contrast: text on background 15.1:1; Matcha on Sumi 8.9:1; Koicha on white
4.0:1.

Kumiko itself follows the user's Omarchy theme: this palette is for the logo,
the README and the social preview, not the bar.

Chosen to stand apart from the other plugins by the same author (gold,
copper, rose, teal and blue are taken); `alternatives/palettes/lineup.png`
shows them side by side. The palettes tried: Sunlight (the first), Andon,
Shu, Fuji, in `alternatives/palettes/` with `compare-palettes.png`.

## Rules for the logo

- **One color first** (`currentColor`), so it can follow a theme. The lit pane
  is the optional accent.
- **It reads at 16px.**
- **Drawn as paths:** no fonts needed.
- **`build.py` regenerates everything:** `python3 branding/build.py`.

## Files

```
branding/
  build.py                  regenerates all of it
  shoji/                    the picked logo
    icon.svg, icon-color.svg          the mark: one color, and with the accent
    wordmark.svg, wordmark-color.svg  "kumiko"
    lockup-light.svg, lockup-dark.svg the README header (light and dark mode)
    tile.svg                          the app tile
    preview.png                       the sheet
  alternatives/
    lattice-k/              the other Kumiko logo
    palettes/               sunlight, andon, shu, fuji; compare-palettes.png, lineup.png
    naming-comparisons/     gobo-window, gobo-leaf; compare-kumiko-gobo.png
icon.svg                    the repo icon (= shoji/tile.svg)
```
