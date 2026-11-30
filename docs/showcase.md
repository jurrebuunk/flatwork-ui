# Showcase

The Flatwork desktop with the `hue-gradient-design` theme, captured on a 1920×1080 laptop panel. Each section links to the files that produce what you see. Colors, fonts and spacing come from the theme's tokens in [`themes/hue-gradient-design/desktop.nix`](../themes/hue-gradient-design/desktop.nix), following its [`DESIGN.md`](../themes/hue-gradient-design/DESIGN.md).

![The full desktop: Alacritty and Firefox tiled in niri, with the bar and a notification](./showcase/desktop.png)

## Applications

### Alacritty, Bash and Fastfetch

![Alacritty running Fastfetch](./showcase/alacritty.png)

- Terminal colors and font: [`apps/alacritty.nix`](../apps/alacritty.nix)
- Prompt: [`apps/bash-prompt.nix`](../apps/bash-prompt.nix)
- Fastfetch layout: [`apps/fastfetch.nix`](../apps/fastfetch.nix)

### Thunar

![Thunar browsing the Flatwork UI repository](./showcase/thunar.png)

- Thunar settings: [`apps/thunar.nix`](../apps/thunar.nix)
- GTK theme, icons and cursor (shared by all GTK apps): [`apps/gtk.nix`](../apps/gtk.nix)

### Firefox

![Firefox showing the Flatwork UI repository](./showcase/firefox.png)

- Browser chrome, policies and profile: [`apps/firefox.nix`](../apps/firefox.nix)

## Desktop shell

The shell is Quickshell, running inside niri. The compositor config is [`desktop/niri.nix`](../desktop/niri.nix), and the shell is packaged by [`desktop/shell/package.nix`](../desktop/shell/package.nix).

### Bar

![The bottom bar with workspaces, telemetry and clock](./showcase/bar.png)

- [`desktop/shell/qml/Bar.qml`](../desktop/shell/qml/Bar.qml)

### Launcher

`Mod+Space` opens the launcher as a bar along the top edge. Type to filter, and use the arrow keys or Tab to pick an app. `Mod+Alt+Space` runs a shell command instead.

![The launcher bar](./showcase/launcher.png)

- [`desktop/shell/qml/Launcher.qml`](../desktop/shell/qml/Launcher.qml)

### Notifications

Notifications show their image, here niri's screenshot preview.

![A screenshot notification with its preview image](./showcase/notification.png)

- [`desktop/shell/qml/Notifications.qml`](../desktop/shell/qml/Notifications.qml)

### Volume and brightness

![The volume OSD](./showcase/osd.png)

- OSD: [`desktop/shell/qml/Notifications.qml`](../desktop/shell/qml/Notifications.qml)
- Symbolic icons drawn in the theme's text color: [`desktop/shell/qml/SymbolicIcon.qml`](../desktop/shell/qml/SymbolicIcon.qml)
