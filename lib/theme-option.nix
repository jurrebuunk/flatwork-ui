# Shared by the NixOS and Home Manager modules: `flatwork.theme` selects a
# theme by name, and modules receive its desktop tokens as the `theme` argument.
{ config, lib, ... }:

let
  flatworkThemes = import ./themes.nix { inherit lib; };
in
{
  options.flatwork.theme = lib.mkOption {
    type = with lib.types; either str attrs;
    default = flatworkThemes.defaults.desktop;
    example = "hue-gradient-design";
    description = ''
      Theme used by the desktop and app modules: a theme name from
      `flatwork-ui.lib.themes`, or a desktop token attrset. The theme must
      have desktop support (a desktop.nix).
    '';
  };

  config._module.args.theme = flatworkThemes.desktopTokens config.flatwork.theme;
}
