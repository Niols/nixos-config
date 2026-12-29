{
  config,
  lib,
  pkgs,
  ...
}:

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
      x_niols.dnsZoneEntries."niols.fr"."medias-old" = {
        type = "CNAME";
        value = "orianne.niols.fr.";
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

    ## FIXME[June 2026]: The following is the legacy media server, kept in case
    ## the new setup on Anastasia isn't up to standard.
    ##
    (mkIf (config.x_niols.thisMachinesName == "orianne") {
      services.jellyfin = {
        enable = true;
        openFirewall = false;
      };
      services.nginx.virtualHosts.medias = {
        serverName = "medias-old.niols.fr";
        forceSSL = true;
        enableACME = true;
        ## from https://jellyfin.org/docs/general/networking/index.html
        locations."/".proxyPass = "http://127.0.0.1:8096";
      };
      users.groups.medias.members = [ "jellyfin" ]; # for read access to medias
    })

    ## On the NFS server, ensure the right permissions are set for the
    ## `/data/medias` endpoint. Also set up a systemd unit that recodes files to
    ## 1080p HEVC.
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

      systemd.services.recode-1080p-hevc = {
        path = [ pkgs.ffmpeg ];
        serviceConfig = {
          Type = "oneshot";
          User = "root";
          Group = "medias";
          Nice = 19; # least possible CPU priority
          ExecStart = "${pkgs.python3}/bin/python -u ${./recode-1080p-hevc.py} /data/medias/movies /data/medias/shows";
        };
      };

      systemd.timers.recode-1080p-hevc = {
        wantedBy = [ "timers.target" ];
        timerConfig.OnCalendar = "daily";
      };
    })
  ];
}
