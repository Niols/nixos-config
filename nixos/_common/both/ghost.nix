{
  config,
  lib,
  machines,
  ...
}:

let
  inherit (lib)
    mkIf
    mkMerge
    optional
    ;

  ghostServer = machines.servers.${config.x_niols.services.ghost.enabledOn};
in
{
  config = mkMerge [
    (mkIf config.x_niols.services.ghost.enabledOnAnyServer ({
      x_niols.dnsZoneEntries."jeannerod.fr"."test-ghost" =
        optional (ghostServer ? ipv4) {
          type = "A";
          value = ghostServer.ipv4;
          octodns.cloudflare.proxied = true;
        }
        ++ optional (ghostServer ? ipv6) {
          type = "AAAA";
          value = ghostServer.ipv6;
          octodns.cloudflare.proxied = true;
        };

      networking.hosts.${ghostServer.internalIp} = [ "ghost.internal" ];
    }))

    (mkIf config.x_niols.services.ghost.enabledOnThisServer ({
      networking.nat = {
        enable = true;
        internalInterfaces = [ "ve-+" ]; # would be `ve-*` with nftables instead of iptables
        externalInterface = "eth0";
      };

      containers.ghost = {
        autoStart = true;
        privateNetwork = true;
        hostAddress = "10.231.136.1";
        localAddress = "10.231.136.2";

        bindMounts."/var/lib/ghost" = {
          hostPath = "/srv/ghost";
          isReadOnly = false;
        };

        config = { pkgs, ... }: {
          system.stateVersion = "25.11";

          programs.nix-ld.enable = true;

          environment.systemPackages =
            let
              pkgs' = pkgs.extend (
                final: _: {
                  nodejs = final.nodejs_24;
                }
              );
            in
            with pkgs';
            [
              ghost-cli
              nodejs
              pnpm
            ];

          users.users.ghost = {
            group = "ghost";
            isSystemUser = true;
            home = "/var/lib/ghost";
            extraGroups = [ "wheel" ];
          };
          users.groups.ghost = { };

          networking.firewall.allowedTCPPorts = [ 2368 ];

          services.mysql = {
            enable = true;
            package = pkgs.mysql84;
            ensureDatabases = [ "ghost" ];
            ensureUsers = [
              {
                name = "ghost";
                ensurePermissions = {
                  "ghost.*" = "ALL PRIVILEGES";
                };
              }
            ];
          };
        };
      };
    }))
  ];
}
