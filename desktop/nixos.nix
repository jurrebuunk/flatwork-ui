# Flatwork desktop, system side: greetd autologin into a locked niri session,
# portals, polkit, PAM, fonts and file-manager services. The user's desktop
# (./home.nix) is set up through Home Manager, whose NixOS module the flake
# imports alongside this one.
{ config, lib, pkgs, ... }:

let
  cfg = config.flatwork.desktop;
  session = pkgs.writeShellApplication {
    name = "flatwork-session";
    runtimeInputs = [ pkgs.niri ];
    text = ''
      export XDG_CURRENT_DESKTOP=niri
      export XDG_SESSION_TYPE=wayland
      # niri-session imports this environment (including NIRI_CONFIG) and runs
      # niri.service, which activates graphical-session.target. Without it the
      # portals, kanshi and other session units refuse to start.
      export NIRI_CONFIG="$HOME/.config/flatwork/niri.kdl"
      exec niri-session
    '';
  };
in
{
  imports = [
    ../lib/theme-option.nix
    ./fonts.nix
  ];

  options.flatwork.desktop = import ./options.nix { inherit lib; } // {
    enable = lib.mkEnableOption "the Flatwork desktop (niri + Quickshell)";
    user = lib.mkOption {
      type = lib.types.str;
      example = "jurre";
      description = "Existing normal user that is logged in automatically into the locked session.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [{
      assertion = config.users.users.${cfg.user}.isNormalUser or false;
      message = "flatwork.desktop.user must be an existing normal user.";
    }];
    system.nixos.tags = [ "flatwork" ];

    programs.niri = { enable = true; package = lib.mkDefault pkgs.niri; useNautilus = false; };
    programs.dconf.enable = true;
    security.polkit.enable = true;
    security.pam.services.gtklock.enableGnomeKeyring = true;
    services.gnome.gnome-keyring.enable = true;
    services.upower.enable = true;
    # The battery menu's [saver] [balanced] [performance] switch. TLP manages
    # power on its own and conflicts with power-profiles-daemon.
    services.power-profiles-daemon.enable = lib.mkDefault (!config.services.tlp.enable);
    # The shell is the only desktop UI; don't launch XDG applets before locking.
    services.xserver.desktopManager.runXdgAutostartIfNone = false;
    services.udev.packages = [ pkgs.brightnessctl ];
    users.users.${cfg.user}.extraGroups = [ "video" ];
    xdg.portal.extraPortals = [ pkgs.xdg-desktop-portal-gtk ];

    # Thunar with plugins, thumbnails, mounts and xfconf settings storage.
    programs.thunar = {
      enable = true;
      plugins = with pkgs; [ thunar-archive-plugin thunar-volman ];
    };
    programs.xfconf.enable = true;
    services.gvfs.enable = true;
    services.tumbler.enable = true;

    # Both initial boot and a compositor restart return to the locked session.
    # gtklock authenticates the user through declarative NixOS PAM configuration.
    services.greetd = {
      enable = true;
      settings = {
        initial_session = { command = "${session}/bin/flatwork-session"; user = cfg.user; };
        default_session = { command = "${session}/bin/flatwork-session"; user = cfg.user; };
      };
    };
    environment.systemPackages = [ session pkgs.gtklock pkgs.brightnessctl ];

    home-manager = {
      useGlobalPkgs = lib.mkDefault true;
      useUserPackages = lib.mkDefault true;
      backupFileExtension = lib.mkDefault "backup";
      users.${cfg.user} = {
        imports = [ ./home.nix ];
        flatwork.theme = config.flatwork.theme;
        flatwork.desktop = { inherit (cfg) launcher outputs autoLock niri; };
        home.username = cfg.user;
        home.homeDirectory = config.users.users.${cfg.user}.home;
      };
    };
  };
}
