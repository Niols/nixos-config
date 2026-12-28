{ config, lib, ... }:

let
  inherit (lib) mkMerge mkIf;

in
{
  config = mkMerge [
    (mkIf config.x_niols.services.medias.enabledOnAnyServer {
      x_niols.dnsZoneEntries."niols.fr"."medias" = {
        type = "CNAME";
        value = "${config.x_niols.services.medias.enabledOn}.niols.fr.";
      };
    })

    (mkIf config.x_niols.services.medias.enabledOnThisServer {
      services.jellyfin = {
        enable = true;
        openFirewall = false;
      };

      services.nginx.virtualHosts.medias = {
        serverName = "medias.niols.fr";
        forceSSL = true;
        enableACME = true;
        ## from https://jellyfin.org/docs/general/networking/index.html
        locations."/".proxyPass = "http://127.0.0.1:8096";
      };

      users.groups.medias.members = [ "jellyfin" ]; # for read access to medias

      ############################################################################
      ## Daily backup

      x_niols.backupJobs.jellyfin = {
        startAt = "*-*-* 06:00:00";
        ## REVIEW: I'm afraid this might be a lot. Review this at some point in the
        ## future to see if some folders should be excluded.
        paths = [ "/var/lib/jellyfin" ];
        repokeyFile = config.age.secrets.hester-jellyfin-backup-repokey.path;
        identityFile = config.age.secrets.hester-jellyfin-backup-identity.path;
      };
    })

    ## On the NFS server, ensure the right permissions are set for the
    ## `/data/medias` endpoint. Also, set up a tdarr for medias size
    ## optimisation.
    ##
    (mkIf config.x_niols.services.nfs.enabledOnThisServer {
      systemd.services.fix-data-medias-permissions = {
        description = "Fix the permissions of the /data/medias shared directory";
        script = ''
          chown -R root:medias /data/medias
          chmod -R u=rwX,go=rX /data/medias
          chmod -R ug=rwX,o=rX /data/medias/scottish-ish   # syncthing \in medias needs write access
        '';
        serviceConfig.Type = "oneshot";
      };

      systemd.timers.fix-data-medias-permissions = {
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnBootSec = "5min";
          OnUnitActiveSec = "5min";
        };
      };

      ## Set up tdarr to control medias sizes. The UI is to be accessed from the
      ## Nebula mesh on its specific port.
      services.tdarr = {
        enable = true;
        nodes.main = { };
      };
      networking.firewall.interfaces."nebula.mesh".allowedTCPPorts = [ 8265 ];
    })
  ];
}
