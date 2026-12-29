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
    ## `/data/medias` endpoint. Also set up a systemd unit that transcodes files
    ## to 1080p AV1 if they have a bigger resolution or an old codec.
    ##
    (mkIf config.x_niols.services.nfs.enabledOnThisServer {
      systemd.services.fix-data-medias-permissions = {
        description = "Fix the permissions of the /data/medias shared directory";
        script = ''
          chown -R medias:medias /data/medias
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

      systemd.services.transcodile = {
        path = [ pkgs.ffmpeg ];
        serviceConfig = {
          Type = "exec";
          User = "medias";
          Group = "medias";
          Nice = 19; # least possible CPU priority within its cgroup
          CPUWeight = "idle"; # only idle CPU within the system slice
          ExecStart = "${pkgs.python3}/bin/python -u ${./transcodile.py} /data/medias/movies /data/medias/shows";
        };
      };

      systemd.timers.transcodile = {
        wantedBy = [ "timers.target" ];
        timerConfig.OnCalendar = "daily";
      };
    })
  ];
}
