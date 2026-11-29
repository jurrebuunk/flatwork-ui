# Agent prompt: install the Flatwork UI desktop

Give this prompt to a coding agent inside a NixOS flake repo:

```text
Set up the Flatwork UI desktop in this NixOS flake repo.

Use the public flake github:jurrebuunk/flatwork-ui. It provides the complete
desktop: greetd autologin into a gtklock-locked niri session, a Quickshell
shell (bar, launcher, notifications, OSD, desktop controls, Polkit dialog),
and themed GTK, Firefox, Alacritty, Thunar, Fastfetch and Bash.

Goal:
- Import the desktop module; do not recreate any of its configuration.
- Keep only machine-specific and personal configuration in this repo.

Steps:
1. Add the input, following this repo's nixpkgs and (if present) home-manager:

     flatwork-ui = {
       url = "github:jurrebuunk/flatwork-ui";
       inputs.nixpkgs.follows = "nixpkgs";
       inputs.home-manager.follows = "home-manager";
     };

2. In the host's NixOS modules:

     imports = [ inputs.flatwork-ui.nixosModules.desktop ];
     flatwork.desktop = {
       enable = true;
       user = "<existing normal user>";
     };

   Optional: flatwork.theme (default "hue-gradient-design"),
   flatwork.desktop.launcher.favorites, .autoLock.timeout,
   .niri.extraBinds (lines inside niri's binds block) and .niri.extraConfig
   (top-level niri config such as outputs and window rules).

3. Remove what the module now provides, to avoid conflicts: other display
   managers or desktops (GNOME, Plasma, other greetd sessions), Waybar, Rofi,
   Mako, SwayOSD, swaybg, other lockers or idle daemons, a hand-written niri
   config, and local GTK/Firefox/Alacritty theming.

4. Keep in this repo: hardware, kernel, users and passwords, secrets,
   networking, monitor profiles (e.g. kanshi), personal applications, and
   personal Home Manager modules under home-manager.users.<user>. Those modules
   receive the theme's tokens as the `theme` argument; do not pass `theme`
   through specialArgs.

5. If the user's Firefox profile lives outside the default
   ~/.config/mozilla/firefox/<profile "default">, set in Home Manager:

     programs.firefox.configPath = "<dir>";
     programs.firefox.profiles.default.path = "<existing profile folder>";

After editing:
- Run `nix flake check` and build the system (`nix build .#nixosConfigurations.<host>.config.system.build.toplevel`).
- Do not switch unless asked. The first boot of a new generation should keep the
  previous generation available in the boot menu.
```
