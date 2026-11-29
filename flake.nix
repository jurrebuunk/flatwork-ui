{
  description = "Flatwork UI: design system, themes and component libraries, and a complete niri + Quickshell desktop for NixOS";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { self, nixpkgs, home-manager, ... }:
    let
      systems = [ "x86_64-linux" "aarch64-linux" ];
      forAllSystems = nixpkgs.lib.genAttrs systems;
      lib = nixpkgs.lib;
      flatworkThemes = import ./lib/themes.nix { inherit lib; };
      inherit (flatworkThemes) themes names;
      themeLib = import ./lib/theme.nix { inherit lib; };
      defaultDesktop = flatworkThemes.desktopTokens flatworkThemes.defaults.desktop;

      # Minimal machine used by the checks to evaluate the whole desktop.
      example = lib.nixosSystem {
        system = "x86_64-linux";
        modules = [
          self.nixosModules.desktop
          {
            flatwork.desktop = { enable = true; user = "flatwork"; };
            users.users.flatwork = { isNormalUser = true; home = "/home/flatwork"; };
            boot.loader.grub.enable = false;
            fileSystems."/" = { device = "none"; fsType = "tmpfs"; };
            system.stateVersion = "26.05";
          }
        ];
      };
    in
    {
      lib = themeLib // {
        inherit (flatworkThemes) themes defaults supporting desktopTokens;
      };

      overlays.default = import ./overlays/default.nix;

      nixosModules = {
        # The complete desktop. Imports Home Manager's NixOS module; consumers
        # that use Home Manager themselves should make `home-manager` follow.
        desktop = {
          imports = [ home-manager.nixosModules.home-manager ./desktop/nixos.nix ];
        };
        default = self.nixosModules.desktop;
        fonts = ./desktop/fonts.nix;
      };

      homeModules = {
        # The user side of the desktop, for systems that already run niri.
        desktop = ./desktop/home.nix;
        theme = ./lib/theme-option.nix;

        # Themed applications, usable without the desktop.
        apps = {
          imports = [
            ./apps/gtk.nix
            ./apps/alacritty.nix
            ./apps/firefox.nix
            ./apps/fastfetch.nix
            ./apps/bash-prompt.nix
            ./apps/thunar.nix
          ];
        };
        gtk = ./apps/gtk.nix;
        alacritty = ./apps/alacritty.nix;
        firefox = ./apps/firefox.nix;
        fastfetch = ./apps/fastfetch.nix;
        bash-prompt = ./apps/bash-prompt.nix;
        thunar = ./apps/thunar.nix;
      };

      # Conventional alias used by many flakes.
      homeManagerModules = self.homeModules;

      packages = forAllSystems (system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          # A theme's package holds whatever its targets produce:
          #   always     DESIGN.md
          #   desktop    palette.json, vars.css, wallpapers/
          #   web        <name>.css, tokens.css, tokens.json, fonts/, components/
          mkThemePackage = name: theme: pkgs.runCommand "flatwork-theme-${name}" { nativeBuildInputs = [ pkgs.nodejs ]; } (''
            mkdir -p "$out"
            cp ${theme.design} "$out/DESIGN.md"
          '' + lib.optionalString (theme.desktop != null) ''
            cp ${pkgs.writeText "palette.json" (themeLib.themeToJson theme.desktop)} "$out/palette.json"
            cp ${pkgs.writeText "vars.css" (themeLib.themeToCssVars theme.desktop)} "$out/vars.css"
            mkdir -p "$out/wallpapers"
            cp ${theme.desktop.wallpaper} "$out/wallpapers/${baseNameOf theme.desktop.wallpaper}"
          '' + lib.optionalString (theme.web != null) ''
            node ${./scripts/build-theme-css.mjs} ${theme.web.dir} "$out"
            cp -R ${theme.web.components} "$out/components"
          '');
          themePackages = lib.mapAttrs' (name: theme: lib.nameValuePair "theme-${name}" (mkThemePackage name theme)) themes;
          shell = import ./desktop/shell/package.nix { inherit pkgs; theme = defaultDesktop; };
          releaseVersion = self.shortRev or "dev";
        in
        {
          flatwork-shell = shell.shell;

          palette-json = pkgs.writeText "flatwork-palette.json" (themeLib.themeToJson defaultDesktop);
          css-vars = pkgs.writeText "flatwork-vars.css" (themeLib.themeToCssVars defaultDesktop);

          all-theme-files = pkgs.runCommand "flatwork-theme-files" { } ''
            mkdir -p "$out/themes"
            ${lib.concatMapStringsSep "\n" (name: ''cp -R ${themePackages."theme-${name}"} "$out/themes/${name}"'') names}
          '';

          wallpapers = pkgs.runCommand "flatwork-wallpapers" { } ''
            mkdir -p "$out"
            ${lib.concatMapStringsSep "\n" (name: ''cp -R ${./themes/${name}/wallpapers}/. "$out/"'') (lib.filter (name: builtins.pathExists ./themes/${name}/wallpapers) names)}
          '';

          release-bundle = pkgs.runCommand "flatwork-ui-${releaseVersion}.tar.gz" { } ''
            bundle="flatwork-ui-${releaseVersion}"
            mkdir -p "$bundle"

            cp ${./README.md} "$bundle/README.md"
            cp ${./PROMPT.md} "$bundle/PROMPT.md"
            cp -R ${./docs} "$bundle/docs"
            cp -R ${self.packages.${system}.all-theme-files} "$bundle/theme-files"
            cp -R ${self.packages.${system}.wallpapers} "$bundle/wallpapers"

            ${pkgs.gnutar}/bin/tar -czf "$out" "$bundle"
          '';

          default = self.packages.${system}.css-vars;
        } // themePackages
      );

      checks = forAllSystems (system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          shell = import ./desktop/shell/package.nix { inherit pkgs; theme = defaultDesktop; };
        in
        {
          no-hardcoded-local-theme-paths = pkgs.runCommand "flatwork-no-local-theme-paths" { src = self; } ''
            if ${pkgs.gnugrep}/bin/grep -R --exclude=flake.nix "/home/jurre" "$src"; then
              echo "Found hardcoded /home/jurre path" >&2
              exit 1
            fi
            touch $out
          '';

          # Each theme needs a design system and at least one target; a web
          # target needs its component library.
          themes-are-complete = pkgs.runCommand "flatwork-themes-are-complete" { } ''
            ${lib.concatMapStringsSep "\n" (name:
              let theme = themes.${name}; in ''
                test -e ${theme.design} || { echo "theme ${name} is missing DESIGN.md" >&2; exit 1; }
                ${lib.optionalString (theme.desktop == null && theme.web == null) ''
                  echo "theme ${name} has neither desktop.nix nor tokens.json" >&2; exit 1
                ''}
                ${lib.optionalString (theme.web != null) ''
                  test -e ${theme.web.dir}/components/index.css || { echo "theme ${name} has tokens.json but no components/index.css" >&2; exit 1; }
                ''}
              '') names}
            touch $out
          '';

          no-old-theme-schema = pkgs.runCommand "flatwork-no-old-theme-schema" { src = self; } ''
            if ${pkgs.gnugrep}/bin/grep -R --exclude=flake.nix "colors\.\(bg\|fg\|gray\|blue\|green\|yellow\|orange\|magenta\|cyan\)" "$src"; then
              echo "Found old theme schema reference" >&2
              exit 1
            fi
            touch $out
          '';

          shell-backend = pkgs.runCommand "flatwork-shell-backend-tests" { nativeBuildInputs = [ pkgs.python3 ]; } ''
            cp ${./desktop/shell/backend.py} backend.py
            cp ${./desktop/shell/test_backend.py} test_backend.py
            python3 -m unittest -v test_backend
            touch "$out"
          '';

          niri-config = pkgs.runCommand "flatwork-niri-config-test" { nativeBuildInputs = [ pkgs.niri ]; } ''
            niri validate --config ${pkgs.callPackage ./desktop/niri.nix {
              theme = defaultDesktop;
              shellCommand = "${shell.shell}/bin/flatwork-shell";
              lockCommand = "${shell.lock}/bin/flatwork-lock";
              startupCommand = "${pkgs.coreutils}/bin/true";
            }}
            touch "$out"
          '';

          # Evaluates the complete desktop (system and Home Manager) without
          # building it.
          desktop-evaluates = pkgs.writeText "flatwork-desktop-evaluates"
            (builtins.unsafeDiscardStringContext example.config.system.build.toplevel.drvPath);
        }
      );

      formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.nixpkgs-fmt);
    };
}
