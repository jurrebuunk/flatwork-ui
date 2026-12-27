# Flatwork UI

![The Flatwork desktop: Alacritty and Firefox tiled in niri, with the bar and a notification](./docs/showcase/desktop.png)

![Alacritty running Fastfetch on the Flatwork desktop](./docs/showcase/alacritty.png)

More screenshots, each with links to the config behind it, are on the [showcase page](./docs/showcase.md).

Flatwork UI is the design platform and the desktop: themes (tokens + design system + component library), a React component library, and a NixOS flake that installs a complete niri + Quickshell desktop: login and lock, bar, launcher, notifications, OSD, per-module bar menus, and themed GTK, Firefox, Alacritty, Thunar, Fastfetch and Bash.

## Themes

Each theme is one folder in `themes/`. What a theme supports follows from the files it has, so adding support later means adding files:

```
themes/<name>/
  DESIGN.md      # required: the design system, the rules behind the tokens
  desktop.nix    # desktop: tokens for GTK, niri, Quickshell and the apps
  wallpapers/    # desktop: referenced from desktop.nix
  tokens.json    # component library: web tokens shared with the JS build
  components/    # component library: index.css + one file per component
  fonts/         # component library: self-hosted woff2
```

| Theme | Desktop | Component library |
| --- | --- | --- |
| [`hue-gradient-design`](./themes/hue-gradient-design) | yes (default) | not yet: add `tokens.json` + `components/` |
| [`flatwork-saas`](./themes/flatwork-saas) | not yet: add `desktop.nix` | yes (default) |

Adding a folder is enough: the flake picks it up as `lib.themes.<name>` and `packages.<system>.theme-<name>`, and the React package builds a stylesheet for every theme with a `tokens.json`. Web themes are built by [`scripts/build-theme-css.mjs`](./scripts/build-theme-css.mjs) for both Nix and npm, so the two ship identical CSS. `nix flake check` fails when a theme has no `DESIGN.md`, no target at all, or a `tokens.json` without `components/index.css`. Selecting a theme without desktop support for the desktop fails with an error naming the themes that have it.

Screenshots of every `flatwork-saas` component, sheet by sheet, are on the [component library page](./docs/flatwork-saas.md).

Component libraries share one contract: `fw-` prefixed classes, `--fw-*` variables, a `.fw` root with `data-theme="dark|light|system"`. A new theme that implements those classes works with the React components unchanged.

The visual direction of the desktop theme is documented in [`themes/hue-gradient-design/DESIGN.md`](./themes/hue-gradient-design/DESIGN.md): flat surfaces, no rounded corners, 1px structural borders, STIX Two Text for human/interface language, IBM Plex Mono for technical language, muted colors, and a restrained workstation feel. Desktop tokens are described in [`docs/theme-schema.md`](./docs/theme-schema.md).

## Desktop

One NixOS module sets up the whole desktop for one user:

```nix
{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    flatwork-ui = {
      url = "github:jurrebuunk/flatwork-ui";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };
  };

  outputs = { nixpkgs, flatwork-ui, ... }: {
    nixosConfigurations.myhost = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [
        ./configuration.nix
        flatwork-ui.nixosModules.desktop
        {
          flatwork.desktop = {
            enable = true;
            user = "me";
          };
          # flatwork.theme = "hue-gradient-design";   # the default
        }
      ];
    };
  };
}
```

What you get:

- **Session.** greetd logs the user in automatically and starts niri through `niri-session`, so `graphical-session.target`, the portals and user services start. A startup gate locks with gtklock first and starts the shell only once the compositor confirms the lock; a failed lock ends the session. swayidle locks after `autoLock.timeout`, on logind lock requests and before sleep.
- **Shell (Quickshell).** Wallpaper, bottom workspace/status bar, a launcher bar along the top edge (windows make room for it while it is open) for applications and shell commands, notifications with images and history, volume/brightness OSD, the Polkit authentication dialog, and one menu per bar module, centred over it: processor (`[c:]`, per-core load, top processes), memory (`[m:]`), display (`[br:]`, night light via gammastep), sound (`[v:]`, output device), Bluetooth (`[bt:]`, connect and pair), battery (`[b:]`, health, power profile, last 6 h), network (`[w:]`, scan, connect with password, add, forget), clock (calendar and notifications, pause/clear) and session (`[⏻]`: lock, suspend, log out, restart, power off). Esc, a click outside or a second click on the module closes a menu; Tab/Shift+Tab and Enter/Space work inside it. Right-click `[v:]` to mute; scroll `[v:]`/`[br:]` to change the level.

  `FLATWORK_SHELL_PREVIEW=1 FLATWORK_SHELL_PREVIEW_MENU=network:password flatwork-shell` shows a menu in one of its states with sample data (`FLATWORK_SHELL_PREVIEW_STATES=battery:low,cpu:hot` sets more, for the bar). The state names match the design's States page.
- **Applications.** GTK 3/4, Firefox, Alacritty, Thunar (with gvfs, tumbler and xfconf), Fastfetch and the Bash prompt, all from the theme's tokens. Fonts, Qogir icons and McMojave cursors are installed.

The module imports Home Manager's NixOS module and configures the user through it. If your configuration uses Home Manager too, make flatwork-ui's `home-manager` input follow yours (as above) and add your own modules to `home-manager.users.<user>` as usual. Inside them the selected theme's desktop tokens are available as the `theme` module argument.

### Options

| Option | Default | |
| --- | --- | --- |
| `flatwork.desktop.enable` | `false` | Enable the desktop. |
| `flatwork.desktop.user` | | Existing normal user that is logged in. |
| `flatwork.theme` | `"hue-gradient-design"` | Theme name, or a desktop token attrset. Needs desktop support. |
| `flatwork.desktop.launcher.favorites` | Firefox, Thunar, VS Code, ... | Applications listed first in the launcher. |
| `flatwork.desktop.outputs` | `{ }` | Per-output scale, e.g. `{ "eDP-1".scale = 1.5; }`. `eDP-1` defaults to the theme's scale. |
| `flatwork.desktop.autoLock.timeout` | `300` | Seconds of inactivity before locking. |
| `flatwork.desktop.niri.extraBinds` | `""` | Extra lines inside niri's `binds` block. |
| `flatwork.desktop.niri.extraConfig` | `""` | Extra top-level niri configuration (outputs, window rules, ...). |
| `flatwork.<app>.enable` | `true` | Per application, in Home Manager: `gtk`, `alacritty`, `firefox`, `fastfetch`, `bashPrompt`, `thunar`. |

### Shortcuts

| Key | Action |
| --- | --- |
| `Super+Return` | Alacritty |
| `Super+Space` / `Super+Alt+Space` | Launcher bar: applications / run a command |
| `Super+,` | Network menu (`qs ipc call desktop menu <id>` opens any menu) |
| `Super+N` | Clock menu: calendar and notification history |
| `Super+Shift+L` | Lock |
| `Super+H/J/K/L`, `Super+Ctrl+H/J/K/L` | Focus / move columns and windows |
| `Super+1…0`, `Super+Ctrl+1…0` | Focus / move to workspace |
| `Print`, `Ctrl+Print`, `Alt+Print`, `Super+Shift+S` | Screenshots |
| Media, volume and brightness keys | Handled by the shell, with OSD |

### Without the full desktop

- `homeModules.desktop`: the user side only, for a system that already runs niri.
- `homeModules.apps`, or one of `homeModules.gtk`, `.alacritty`, `.firefox`, `.fastfetch`, `.bash-prompt`, `.thunar`: themed applications only. Choose the theme with `flatwork.theme` (from `homeModules.theme`, which they import).
- `nixosModules.fonts`: the font set.

The previous Waybar, Rofi, Mako and SwayOSD modules were replaced by the shell. Pin `github:jurrebuunk/flatwork-ui/v0.2.0` to keep using them.

## Flake outputs

```nix
flatwork-ui.lib.themes.<name>           # { name, design, desktop, web }; desktop/web are null when unsupported
flatwork-ui.lib.defaults                # { desktop = "hue-gradient-design"; web = "flatwork-saas"; }
flatwork-ui.lib.desktopTokens "<name>"  # a theme's desktop tokens, with a clear error when unsupported

flatwork-ui.nixosModules.desktop        # the complete desktop (also `default`)
flatwork-ui.nixosModules.fonts
flatwork-ui.homeModules.desktop         # also: apps, theme, gtk, alacritty, firefox, fastfetch, bash-prompt, thunar

flatwork-ui.packages.<system>.theme-<name>    # everything a theme produces (see below)
flatwork-ui.packages.<system>.css-vars        # default desktop theme as CSS variables
flatwork-ui.packages.<system>.palette-json    # default desktop theme as JSON
flatwork-ui.packages.<system>.flatwork-shell  # the shell, built with the default theme
```

A theme package contains `DESIGN.md`; a desktop theme adds `palette.json`, `vars.css` and `wallpapers/`; a component-library theme adds `<name>.css` (fonts, tokens and every component in one file), `tokens.css`, `tokens.json`, `fonts/` and `components/`.

## React

```bash
npm i @flatwork-ui/react
```

```tsx
import "@flatwork-ui/react/styles/flatwork-saas.css";
import { FlatworkRoot, Button, Icon } from "@flatwork-ui/react";
```

See [`packages/react/README.md`](./packages/react/README.md). `npm run dev` in the repo root opens a showcase of every component.

## Releases and downloads

Nix users pin a tag:

```nix
flatwork-ui.url = "github:jurrebuunk/flatwork-ui/v1.0.0";
```

Release assets are built automatically for non-Nix use:

- `flatwork-vars.css`: CSS custom properties for the default desktop theme.
- `flatwork-palette.json`: JSON tokens for the default desktop theme.
- `flatwork-theme-files.tar.gz`: every theme package.
- `flatwork-wallpapers.tar.gz`: the wallpaper assets.
- `flatwork-ui-vX.Y.Z.tar.gz`: docs, theme files and wallpapers.
- `flatwork-saas.tar.gz`: the flatwork-saas web theme: bundled CSS, tokens, fonts, design system.
- `flatwork-ui-react-X.Y.Z.tgz`: the React package as a tarball (`npm i <url>`); the normal install is `npm i @flatwork-ui/react`.

See [`docs/releasing.md`](./docs/releasing.md).

## Checks

```bash
nix flake check
```

The checks cover theme completeness, hardcoded local paths, the shell backend tests, validation of the generated niri config with the stock binary, and an evaluation of the complete desktop on an example machine.
