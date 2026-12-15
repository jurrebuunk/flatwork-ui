{ pkgs, theme, launcherOrder ? [ ] }:

let
  helper = pkgs.writeShellApplication {
    name = "flatwork-shell-helper";
    runtimeInputs = [ pkgs.brightnessctl pkgs.networkmanager pkgs.niri pkgs.bluez pkgs.power-profiles-daemon ];
    text = ''exec ${pkgs.python3}/bin/python3 ${./backend.py} "$@"'';
  };
  lock = pkgs.writeShellApplication {
    name = "flatwork-lock";
    runtimeInputs = [ pkgs.coreutils pkgs.util-linux pkgs.gtklock pkgs.niri ];
    text = ''
      : "''${XDG_RUNTIME_DIR:?A graphical user session is required}"
      : "''${WAYLAND_DISPLAY:?A Wayland display is required}"
      export GDK_BACKEND=wayland
      display="''${WAYLAND_DISPLAY##*/}"
      # The descriptor stays open in gtklock's daemon. Scope the mutex to
      # this display so a second session cannot bypass its own startup lock.
      exec 9>"$XDG_RUNTIME_DIR/flatwork-gtklock-$display.lock"
      flock --nonblock 9 || exit 0
      # gtklock 4's daemon parent waits for the compositor's locked event.
      # An unsuccessful lock therefore returns nonzero to the startup gate.
      if gtklock --daemonize; then exit 0; fi
      # The parent gives up after one second, so a slow start also returns
      # nonzero while the daemon goes on to lock. A failed lock makes the
      # daemon exit at once, releasing the mutex it inherited.
      exec 9>&-
      for _ in $(seq 50); do
        if flock --nonblock "$XDG_RUNTIME_DIR/flatwork-gtklock-$display.lock" true; then
          # Fail closed for manual and suspend locks as well as initial login.
          niri msg action quit --skip-confirmation || true
          exit 1
        fi
        sleep 0.1
      done
    '';
  };
  themeQml = ''
    pragma Singleton
    import QtQuick
    QtObject {
      readonly property var colors: ${builtins.toJSON theme.colors}
      readonly property var fonts: ${builtins.toJSON theme.fonts}
      readonly property string wallpaper: "${theme.wallpaper}"
      readonly property string iconTheme: ${builtins.toJSON theme.icons.name}
      readonly property int barHeight: ${toString theme.layout.bar.height}
      // Share of the screen width the top and bottom bars span, centered.
      readonly property real barWidth: 0.6
      // niri's window gap; niri.nix adds a -3px strut to it at the screen edges.
      readonly property int windowGap: ${toString theme.layout.panel.gap}
      readonly property int panelWidth: ${toString theme.layout.panel.width}
      readonly property var launcherOrder: ${builtins.toJSON launcherOrder}
      readonly property string helper: "${helper}/bin/flatwork-shell-helper"
      readonly property string lockCommand: "${lock}/bin/flatwork-lock"
      readonly property string nightLight: "${pkgs.gammastep}/bin/gammastep"
      readonly property string terminal: "${pkgs.alacritty}/bin/alacritty"
      readonly property string htop: "${pkgs.htop}/bin/htop"
    }
  '';
  shellConfig = pkgs.runCommand "flatwork-quickshell-config" { } ''
    mkdir -p "$out"
    cp -r ${./qml}/. "$out/"
    cp ${pkgs.writeText "Theme.qml" themeQml} "$out/Theme.qml"
    printf 'singleton Theme 1.0 Theme.qml\n' > "$out/qmldir"
    for file in "$out"/*.qml; do
      type=$(basename "$file" .qml)
      case "$type" in Theme|shell) continue ;; esac
      printf '%s 1.0 %s.qml\n' "$type" "$type" >> "$out/qmldir"
    done
  '';
  shell = pkgs.writeShellApplication {
    name = "flatwork-shell";
    runtimeInputs = [ pkgs.quickshell pkgs.niri pkgs.systemd pkgs.networkmanagerapplet pkgs.xdg-utils ];
    text = ''
      export QT_QPA_PLATFORM=wayland
      export QT_QUICK_CONTROLS_STYLE=Basic
      export QT_QPA_PLATFORMTHEME=gtk3
      exec qs --path ${shellConfig} "$@"
    '';
  };
in
{
  inherit helper lock shell shellConfig;
}
