# Theme discovery. Every folder in ../themes is a theme; what it supports is
# decided by which files it has, so adding a target later is adding a file:
#
#   DESIGN.md      required: the design system, the rules behind the tokens
#   desktop.nix    desktop target: tokens for GTK, Niri, Quickshell, apps
#   tokens.json    component-library target (with components/index.css):
#                  web tokens shared with the JS build and @flatwork-ui/react
{ lib }:

let
  root = ../themes;
  has = dir: file: builtins.pathExists (dir + "/${file}");

  mkTheme = name:
    let dir = root + "/${name}"; in
    {
      inherit name;
      design = dir + "/DESIGN.md";
      desktop = if has dir "desktop.nix" then import (dir + "/desktop.nix") else null;
      web =
        if has dir "tokens.json" then {
          dir = dir;
          tokens = builtins.fromJSON (builtins.readFile (dir + "/tokens.json"));
          components = dir + "/components";
        } else null;
    };

  names = lib.attrNames (lib.filterAttrs (_: type: type == "directory") (builtins.readDir root));
  themes = lib.genAttrs names mkTheme;

  # The theme each target uses when none is chosen.
  defaults = {
    desktop = "hue-gradient-design";
    web = "flatwork-saas";
  };

  supporting = target: lib.filter (name: themes.${name}.${target} != null) names;

  # Accepts a theme name, a theme from `themes`, or raw desktop tokens.
  desktopTokens = theme:
    let
      resolved =
        if builtins.isString theme then
          themes.${theme} or (throw "flatwork: unknown theme '${theme}'. Available: ${lib.concatStringsSep ", " names}")
        else theme;
    in
    if resolved ? colors then resolved
    else if resolved.desktop or null != null then resolved.desktop
    else throw "flatwork: theme '${resolved.name or "?"}' has no desktop support yet (no desktop.nix). Desktop themes: ${lib.concatStringsSep ", " (supporting "desktop")}";
in
{
  inherit themes names defaults supporting desktopTokens;
}
