# Theme schema

A theme is a folder in `themes/` (see the README). `lib/themes.nix` turns it into:

```nix
{
  name = "<folder name>";
  design = ./DESIGN.md;
  desktop = import ./desktop.nix;     # or null without desktop.nix
  web = { dir; tokens; components; }; # or null without tokens.json
}
```

This page describes `desktop.nix`, the tokens read by the desktop and app modules. Component-library tokens (`tokens.json`) are documented by the build in [`scripts/build-theme-css.mjs`](../scripts/build-theme-css.mjs) and the [`flatwork-saas`](../themes/flatwork-saas) theme.

## Adding desktop support to a theme

Create `desktop.nix` (and `wallpapers/`) with every field below. The flake then lists the theme as a desktop theme, `flatwork.theme = "<name>"` works, and `packages.<system>.theme-<name>` gains `palette.json`, `vars.css` and the wallpaper. A theme that also has `tokens.json` can derive its desktop values from it with `builtins.fromJSON`.

## Adding a component library to a theme

Add `tokens.json`, `components/index.css` and, when needed, `fonts/`, following the `flatwork-saas` contract (`fw-` classes, `--fw-*` variables). The React package and the theme package pick it up automatically.

## Desktop tokens

Required top-level fields:

```nix
{
  name = "theme-name";
  wallpaper = ./wallpapers/example.jpg;
  colors = { ... };
  fonts = { ... };
  geometry = { ... };
  display = { scale = 1.0; };
  layout = { ... };
  animation = { ... };
  icons = { name = "..."; package = "..."; };
  cursor = { name = "..."; package = "..."; size = 12; };
  gtk = { preferDark = true; ... };
}
```

### Colors

```nix
colors = {
  background surface surfaceAlt
  text textMuted textFaint
  border borderStrong
  accent accentBright accentSoft highlight
  error success warning secondary
  states = { default hover active focus disabled error success warning; };
  terminal = {
    black red green yellow blue magenta cyan white
    brightBlack brightRed brightGreen brightYellow brightBlue brightMagenta brightCyan brightWhite
    foreground background cursor
  };
};
```

### Fonts

```nix
fonts = {
  serif = "STIX Two Text";
  serifItalic = "STIX Two Text Italic";
  mono = "IBM Plex Mono Text";
  monoItalic = "IBM Plex Mono Italic";
  sizes = { ui serifUi label document; };
  roles = { display heading subheading body supporting label caption technicalMetadata terminal code; };
};
```

### Geometry and layout

```nix
geometry = {
  radius = 0;
  radiusPx = "0px";
  border = { width = 1; widthPx = "1px"; emphasisWidth = 2; emphasisWidthPx = "2px"; };
  focusOutline = { width = 2; widthPx = "2px"; color = "#..."; };
  shadow = "none";
  boxShadow = "none";
};

layout = {
  spacing = { none xxs xs sm md lg xl xxl xxxl; };
  bar = { height sideMargin; };          # bottom bar height and fixed side inset in px
  panel = { gap padding width; };        # launcher width and height
  notification = { width padding margin; };
};
```
