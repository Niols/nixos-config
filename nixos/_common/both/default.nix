{
  config,
  lib,
  machines,
  inputs,
  ...
}:

let
  inherit (builtins)
    toJSON
    ;

  inherit (lib)
    mkOption
    types
    attrNames
    ;

  inherit (config.x_niols) thisMachinesName;

in
{
  imports = [
    ./ahrefs-vpn.nix
    ./backup.nix
    ./boot.nix
    ./call.nix
    ./cloud.nix
    ./databases.nix
    ./dancelor.nix
    ./dns.nix
    ./ftp-server.nix
    ./git-server.nix
    ./ids.nix
    ./matrix.nix
    ./medias.nix
    ./monitoring.nix
    ./motd.nix
    ./network.nix
    ./nfs.nix
    ./nginx.nix
    ./nix-cache.nix
    ./pairing.nix
    ./ssh.nix
    ./syncthing.nix
    ./syncthing-server.nix # FIXME: merge?
    ./systemStateVersion.nix
    ./teamspeak.nix
    ./torrent.nix
    ./users.nix
    ./web.nix
    inputs.nix-index-database.nixosModules.default
  ];

  config = {
    x_niols.services = {
      ahrefs-vpn-tunnel.enabledOn = "helga";
      call.enabledOn = "helga";
      cloud.enabledOn = "anastasia";
      dancelor.enabledOn = "orianne";
      dns.enabledOn = "orianne";
      ftp.enabledOn = "anastasia";
      git.enabledOn = "anastasia";
      matrix.enabledOn = "helga";
      medias.enabledOn = "anastasia";
      monitor.enabledOn = "orianne";
      nfs.enabledOn = "anastasia";
      nix-cache.enabledOn = "anastasia";
      syncthing.enabledOn = "anastasia";
      teamspeak.enabledOn = "helga";
      torrent.enabledOn = "orianne";
      web.enabledOn = "helga";
    };

    environment.systemPackages = config.x_niols.commonPackages;
    programs.nix-index-database.comma.enable = true;

    security.polkit.extraConfig = lib.mkIf (config.x_niols.polkitPasswordlessServices != [ ]) ''
      polkit.addRule(function (action, subject) {
        if (
          action.id == "org.freedesktop.systemd1.manage-units" &&
          (${toJSON config.x_niols.polkitPasswordlessServices}).indexOf(action.lookup("unit")) >= 0 &&
          subject.isInGroup("users")
        ) {
          return polkit.Result.YES;
        }
      });
    '';
  };

  options.x_niols = {
    thisMachinesName = mkOption {
      description = ''
        The name of the machine, eg. “wallace”. It should be capitalised. It
        should only contain ASCII characters.
      '';
      type = types.enum (attrNames machines.all);
    };

    polkitPasswordlessServices = mkOption {
      description = ''
        List of systemd unit names that users in the "users" group
        should be allowed to manage without a password (via polkit).
      '';
      type = types.listOf types.str;
      default = [ ];
    };

    services = mkOption {
      description = ''
        Map specifying on which server which service should be running.
      '';
      example = {
        nix-cache = "siegfried";
        cloud = "orianne";
      };
      type = types.attrsOf (
        types.submodule (
          { config, ... }:
          {
            options = {
              enabledOn = mkOption {
                description = ''
                  On which server this service should be running, or `null` if the service should be disabled.
                '';
                type = types.nullOr (types.enum (attrNames machines.servers));
              };
              enabledOnAnyServer = mkOption {
                description = ''
                  Whether the service is enabled at all.
                '';
                type = types.bool;
                default = config.enabledOn != null;
                readOnly = true;
              };
              enabledOnThisServer = mkOption {
                description = ''
                  Whether the service is running on the machine for which we are currently evaluating the configuration.
                '';
                type = types.bool;
                default = config.enabledOn == thisMachinesName;
                readOnly = true;
              };
              enabledOnOtherServer = mkOption {
                description = ''
                  Whether the service is running on a machine that is not the current one.
                '';
                type = types.bool;
                default = (config.enabledOn != null) && (config.enabledOn != thisMachinesName);
                readOnly = true;
              };
            };
          }
        )
      );
    };
  };
}
