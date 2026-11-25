<h1 align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="branding/shoji/lockup-dark.svg">
    <img alt="Kumiko" src="branding/shoji/lockup-light.svg" width="360">
  </picture>
</h1>

Workspaces for the Omarchy bar: names, app icons, a layout button, more tiling
layouts, and patterns (saved workspace arrangements).

**In development.** Kumiko is a hard fork of
[Konospaces](https://github.com/xvvhang/omarchy-konospaces-plugin) by Alec Xu
(MIT), which is derived from Omarchy's own workspaces widget.

## Optional: Grid, Columns and Rows

The bar widget works on its own. Kumiko's extra layouts run inside Hyprland,
which a plugin can't set up by itself, so they take one step:

```sh
~/.config/omarchy/plugins/io.github.cwilliams5.kumiko/install.sh
```

It links `~/.config/hypr/kumiko.lua` to the plugin and adds one guarded line
to `~/.config/hypr/hyprland.lua` (if the plugin is ever removed, the line does
nothing). `uninstall.sh` takes both out again. The layout menu then offers
Grid, Columns and Rows; Super+arrows and Super+Shift+arrows move focus and
windows as usual, and Super+minus / Super+equals resize them.
