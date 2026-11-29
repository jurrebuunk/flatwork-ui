# Flatwork desktop, user side: niri configuration, the Quickshell shell,
# locking and idle, and the themed applications. Imported for the desktop
# user by ./nixos.nix; can also be imported on its own by a Home Manager user
# whose system already runs niri.
{ config, lib, pkgs, theme, ... }:

let
  cfg = config.flatwork.desktop;
  c = theme.colors;
  desktop = import ./shell/package.nix {
    inherit pkgs theme;
    launcherOrder = cfg.launcher.favorites;
  };
  startup = pkgs.writeShellApplication {
    name = "flatwork-desktop-start";
    runtimeInputs = [ pkgs.niri pkgs.systemd pkgs.dbus desktop.lock ];
    text = ''
      export XDG_CURRENT_DESKTOP=niri
      export XDG_SESSION_TYPE=wayland
      # Includes the Electron/X11 hints from niri's environment block so apps
      # started from the shell (a systemd user service) get them as well.
      dbus-update-activation-environment --systemd WAYLAND_DISPLAY DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE NIRI_SOCKET \
        NIXOS_OZONE_WL ELECTRON_OZONE_PLATFORM_HINT ELECTRON_ENABLE_WAYLAND OZONE_PLATFORM XCURSOR_SIZE XCURSOR_THEME
      # Do not start the desktop UI unless gtklock confirms the compositor
      # has acquired the session lock. A failure ends the autologin session.
      if ! flatwork-lock; then
        niri msg action quit --skip-confirmation || true
        exit 1
      fi
      systemctl --user start swayidle.service flatwork-shell.service
    '';
  };
in
{
  imports = [
    ../lib/theme-option.nix
    ../apps/gtk.nix
    ../apps/alacritty.nix
    ../apps/bash-prompt.nix
    ../apps/firefox.nix
    ../apps/fastfetch.nix
    ../apps/thunar.nix
  ];

  options.flatwork.desktop = import ./options.nix { inherit lib; };

  config = {
    home.stateVersion = lib.mkDefault "24.05";
    programs.bash.enable = true;
    home.packages = [
      desktop.shell desktop.lock desktop.helper
      pkgs.alacritty pkgs.xwayland-satellite
      pkgs.networkmanagerapplet pkgs.blueman pkgs.playerctl
      pkgs.grim pkgs.slurp pkgs.wl-clipboard
    ];
    # Qt's GTK platform integration reads the same GTK font and Qogir icons.
    home.sessionVariables.QT_QPA_PLATFORMTHEME = "gtk3";

    xdg.configFile."flatwork/niri.kdl".source = pkgs.callPackage ./niri.nix {
      inherit theme;
      inherit (cfg) outputs;
      inherit (cfg.niri) extraBinds extraConfig;
      shellCommand = "${desktop.shell}/bin/flatwork-shell";
      lockCommand = "${desktop.lock}/bin/flatwork-lock";
      startupCommand = "${startup}/bin/flatwork-desktop-start";
    };
    xdg.configFile."gtklock/config.ini".text = ''
      [main]
      time-format=%H:%M
      date-format=%A, %d %B %Y
    '';
    xdg.configFile."gtklock/style.css".text = ''
      window {
        background-image: url("${theme.wallpaper}");
        background-size: cover;
        background-position: center;
        background-color: ${c.background};
        color: ${c.text};
        font-family: "${theme.fonts.serif}";
        font-size: ${toString theme.fonts.sizes.serifUi}pt;
      }
      #window-box {
        background: ${c.background};
        border: 1px solid ${c.border};
        border-radius: 0;
        padding: 24px;
      }
      entry, button {
        background: ${c.background};
        color: ${c.text};
        border: 1px solid ${c.border};
        border-radius: 0;
        box-shadow: none;
      }
      entry:focus, button:focus { border-color: ${c.accentBright}; }
      button:hover { background: ${c.surface}; }
      #error-label { color: ${c.error}; }
      #clock-label { font-family: "${theme.fonts.mono}"; }
      #date-label { color: ${c.textMuted}; font-style: italic; }
    '';

    systemd.user.services.flatwork-shell = {
      Unit = {
        Description = "Flatwork desktop shell (Quickshell)";
        PartOf = [ "graphical-session.target" ];
        After = [ "graphical-session.target" ];
        ConditionEnvironment = "WAYLAND_DISPLAY";
      };
      Service = {
        ExecStart = "${desktop.shell}/bin/flatwork-shell";
        Restart = "on-failure";
        RestartSec = 2;
        # Keep the user manager's PATH: applications launched from the shell
        # (Firefox, Thunar, ...) inherit it. flatwork-shell prepends its own tools.
      };
      # Started by the lock-confirmed startup gate, never by autologin directly.
    };
    services.swayidle = {
      enable = true;
      extraArgs = [ "-w" ];
      events = {
        before-sleep = "${desktop.lock}/bin/flatwork-lock";
        after-resume = "${desktop.lock}/bin/flatwork-lock";
        lock = "${desktop.lock}/bin/flatwork-lock";
      };
      timeouts = [{ timeout = cfg.autoLock.timeout; command = "${desktop.lock}/bin/flatwork-lock"; }];
    };
    systemd.user.services.swayidle.Install.WantedBy = lib.mkForce [ ];

    # niri.service pulls in xdg-desktop-autostart.target. The bar has no tray
    # applets by design and the shell controls cover networking/Bluetooth, so
    # keep the applets from autostarting (they remain available as applications).
    xdg.configFile."autostart/nm-applet.desktop".text = "[Desktop Entry]\nType=Application\nName=nm-applet\nHidden=true\n";
    xdg.configFile."autostart/blueman.desktop".text = "[Desktop Entry]\nType=Application\nName=blueman\nHidden=true\n";
  };
}
