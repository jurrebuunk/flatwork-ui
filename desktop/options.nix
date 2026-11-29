# Desktop options shared by the NixOS module (which forwards them to the
# user's Home Manager configuration) and the Home Manager module.
{ lib }:

{
  launcher.favorites = lib.mkOption {
    type = with lib.types; listOf str;
    default = [ "Firefox" "Thunar File Manager" "Visual Studio Code" "Bluetooth Manager" "Chromium" "Moonlight" "Displays" "LibreOffice Writer" "Supersonic" ];
    description = "Application names (prefix match) listed first in the launcher, in order. Only installed applications appear.";
  };

  outputs = lib.mkOption {
    type = lib.types.attrsOf (lib.types.submodule {
      options.scale = lib.mkOption {
        type = lib.types.numbers.positive;
        description = "Output scale; fractional values such as 1.25 or 1.5 are supported.";
      };
    });
    default = { };
    example = { "eDP-1".scale = 1.5; };
    description = "Per-output settings by connector name. eDP-1 defaults to the theme's display scale.";
  };

  autoLock.timeout = lib.mkOption {
    type = lib.types.ints.positive;
    default = 300;
    description = "Seconds of inactivity before the session locks.";
  };

  niri.extraBinds = lib.mkOption {
    type = lib.types.lines;
    default = "";
    example = ''XF86Launch8 { spawn "my-dictation"; }'';
    description = "Extra lines inside niri's binds block.";
  };

  niri.extraConfig = lib.mkOption {
    type = lib.types.lines;
    default = "";
    example = ''output "HDMI-A-1" { scale 1.5; }'';
    description = "Extra top-level niri configuration.";
  };
}
