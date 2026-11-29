{ pkgs, theme, shellCommand, lockCommand, startupCommand, outputs ? { }, extraBinds ? "", extraConfig ? "" }:

let
  c = theme.colors;
  gap = theme.layout.spacing.md + 3;
  # The theme's scale applies to the laptop panel unless the machine sets it.
  allOutputs = { "eDP-1" = { scale = theme.display.scale; }; } // outputs;
  outputBlocks = pkgs.lib.concatStringsSep "\n" (pkgs.lib.mapAttrsToList (name: output:
    ''output "${name}" { scale ${toString output.scale}; }''
  ) allOutputs);
  workspaceBinds = pkgs.lib.concatMapStringsSep "\n" (i: ''
    Mod+${toString (pkgs.lib.mod i 10)} { focus-workspace ${toString i}; }
    Mod+Ctrl+${toString (pkgs.lib.mod i 10)} { move-column-to-workspace ${toString i}; }
  '') (pkgs.lib.range 1 10);
in
pkgs.writeText "flatwork-niri-config.kdl" ''
  prefer-no-csd
  // Same Electron/X11 hints as the original desktop. Stock niri runs
  // xwayland-satellite itself and sets DISPLAY.
  environment {
    XCURSOR_SIZE "${toString theme.cursor.size}"
    XCURSOR_THEME "${theme.cursor.name}"
    NIXOS_OZONE_WL ""
    ELECTRON_OZONE_PLATFORM_HINT "x11"
    ELECTRON_ENABLE_WAYLAND "0"
    OZONE_PLATFORM "x11"
  }
  cursor {
    xcursor-theme "${theme.cursor.name}"
    xcursor-size ${toString theme.cursor.size}
  }
  hotkey-overlay { skip-at-startup; }
  input {
    mod-key "Super"
    mod-key-nested "Alt"
    keyboard { repeat-delay 180; repeat-rate 35; }
    touchpad {
      tap
      dwt
      natural-scroll
      middle-emulation
      tap-button-map "left-middle-right"
      click-method "button-areas"
      scroll-method "two-finger"
    }
  }
  layout {
    gaps ${toString gap}
    struts { left -3; right -3; top -3; bottom -3; }
    center-focused-column "never"
    default-column-width {}
    background-color "${c.background}"
    focus-ring { off; }
    border {
      width ${toString theme.geometry.border.width}
      active-color "${c.accent}"
      inactive-color "${c.border}"
      urgent-color "${c.error}"
    }
    shadow {
      on
      softness 0
      spread 3
      offset x=0 y=0
      color "${c.background}"
      inactive-color "${c.background}"
    }
  }
  animations { slowdown 0.65; }
  ${outputBlocks}
  overview { zoom 0.5; backdrop-color "${c.background}"; }
  gestures { hot-corners { off; }; }
  window-rule {
    match title="^Hermes$"
    open-floating true
    default-column-width { fixed 600; }
    default-window-height { fixed 600; }
  }
  spawn-at-startup "${startupCommand}"
  binds {
    Mod+Return { spawn "${pkgs.alacritty}/bin/alacritty"; }
    Mod+Space { spawn "${shellCommand}" "ipc" "call" "desktop" "launcher" "drun"; }
    Mod+Alt+Space { spawn "${shellCommand}" "ipc" "call" "desktop" "launcher" "run"; }
    Mod+Comma { spawn "${shellCommand}" "ipc" "call" "desktop" "controls"; }
    Mod+N { spawn "${shellCommand}" "ipc" "call" "desktop" "notifications"; }
    Mod+X { close-window; }
    Mod+Shift+R { spawn "${pkgs.niri}/bin/niri" "msg" "action" "load-config-file"; }
    Mod+Ctrl+Q { quit skip-confirmation=true; }
    Mod+H { focus-column-left; }
    Mod+J { focus-window-down; }
    Mod+K { focus-window-up; }
    Mod+L { focus-column-right; }
    Mod+Ctrl+H { move-column-left; }
    Mod+Ctrl+J { move-window-down; }
    Mod+Ctrl+K { move-window-up; }
    Mod+Ctrl+L { move-column-right; }
    ${workspaceBinds}
    Mod+A { center-column; }
    Mod+E { toggle-column-tabbed-display; }
    Mod+G { consume-window-into-column; }
    Mod+S { set-column-display "tabbed"; }
    Mod+W { toggle-column-tabbed-display; }
    Mod+M { maximize-column; }
    Mod+F { fullscreen-window; }
    Mod+D { toggle-window-floating; }
    Mod+Shift+F { toggle-window-floating; }
    Mod+Ctrl+F { maximize-column; }
    Mod+Minus { set-column-width "-10%"; }
    Mod+Equal { set-column-width "+10%"; }
    Mod+Shift+L { spawn "${lockCommand}"; }
    Mod+Escape { toggle-keyboard-shortcuts-inhibit; }
    Print { screenshot; }
    Ctrl+Print { screenshot-screen; }
    Alt+Print { screenshot-window; }
    Mod+Shift+S { spawn-sh "${pkgs.grim}/bin/grim -g \"$(${pkgs.slurp}/bin/slurp)\" - | ${pkgs.wl-clipboard}/bin/wl-copy"; }
    Mod+WheelScrollUp cooldown-ms=150 { focus-workspace-up; }
    Mod+WheelScrollDown cooldown-ms=150 { focus-workspace-down; }
    Mod+WheelScrollLeft { focus-column-left; }
    Mod+WheelScrollRight { focus-column-right; }
    Mod+MouseMiddle { close-window; }
    XF86AudioRaiseVolume { spawn "${shellCommand}" "ipc" "call" "desktop" "volume" "up"; }
    XF86AudioLowerVolume { spawn "${shellCommand}" "ipc" "call" "desktop" "volume" "down"; }
    XF86AudioMute { spawn "${shellCommand}" "ipc" "call" "desktop" "volume" "mute"; }
    XF86AudioMicMute { spawn "${pkgs.wireplumber}/bin/wpctl" "set-mute" "@DEFAULT_AUDIO_SOURCE@" "toggle"; }
    XF86AudioPlay { spawn "${pkgs.playerctl}/bin/playerctl" "play-pause"; }
    XF86AudioPause { spawn "${pkgs.playerctl}/bin/playerctl" "pause"; }
    XF86AudioStop { spawn "${pkgs.playerctl}/bin/playerctl" "stop"; }
    XF86AudioNext { spawn "${pkgs.playerctl}/bin/playerctl" "next"; }
    XF86AudioPrev { spawn "${pkgs.playerctl}/bin/playerctl" "previous"; }
    XF86MonBrightnessUp { spawn "${shellCommand}" "ipc" "call" "desktop" "brightness" "up"; }
    XF86MonBrightnessDown { spawn "${shellCommand}" "ipc" "call" "desktop" "brightness" "down"; }
    ${extraBinds}
  }
  ${extraConfig}
''
