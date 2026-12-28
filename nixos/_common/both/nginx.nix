{ config, lib, ... }:

let
  inherit (lib)
    mkOption
    mkIf
    mkDefault
    optionalString
    types
    ;

in
{
  options.x_niols.nginxXSSProtection = mkOption {
    type = types.bool;
    default = true;
    description = ''
      Whether to add the `X-XSS-Protection: 1; mode=block` header to all responses,
      which enables the browser's built-in XSS protection. This is a good security
      measure, but it can cause issues with some services.
    '';
  };

  options.x_niols.nginxXFrameOptionsDeny = mkOption {
    type = types.bool;
    default = true;
    description = ''
      Whether to add the `X-Frame-Options: DENY` header to all responses, which
      prevents embedding the site as a frame. This is a good security measure,
      but it can cause issues with some services.
    '';
  };

  config = mkIf config.x_niols.isServer {
    networking.firewall.allowedTCPPorts = [
      80
      443
    ];

    services.nginx = {
      enable = true;

      ## FIXME: Re-enable, but also fix the configuration. To be done once other
      ## modules of nixpkgs (eg. rutorrent) generate valid nginx configuration.
      checkConfig.skips = [
        "ssl_ecdh_curve"
        "try_files_is_evil_too" # Nextcloud
        "proxy_buffering_off" # Nextcloud
        "default_server_flag" # Nextcloud
        "add_header_redefinition" # Dancelor
        "unanchored_regex" # rutorrent
      ];

      ## The default `client_max_body_size` is 1M, which might not be enough for
      ## everything. In particular, JellyFin requires more for the posters etc.
      clientMaxBodySize = mkDefault "20M";

      ## NOTE: Hardened setup as per https://nixos.wiki/wiki/Nginx

      recommendedGzipSettings = true;
      recommendedOptimisation = true;
      recommendedProxySettings = true;
      recommendedTlsSettings = true;

      ## Only allow PFS-enabled ciphers with AES256
      sslCiphers = "AES256+EECDH:AES256+EDH:!aNULL";

      commonHttpConfig = ''
        ## Add HSTS header with preloading to HTTPS requests.
        ## Adding this header to HTTP requests is discouraged
        map $scheme $hsts_header {
            https   "max-age=31536000; includeSubdomains; preload";
        }
        add_header Strict-Transport-Security $hsts_header;

        ## Enable CSP for your services.
        #add_header Content-Security-Policy "script-src 'self'; object-src 'none'; base-uri 'none';" always;

        ## Minimize information leaked to other domains
        add_header 'Referrer-Policy' 'origin-when-cross-origin';

        ${optionalString config.x_niols.nginxXFrameOptionsDeny ''
          ## Disable embedding as a frame
          add_header X-Frame-Options DENY;
        ''}

        ## Prevent injection of code in other mime types (XSS Attacks)
        add_header X-Content-Type-Options nosniff;

        ${optionalString config.x_niols.nginxXSSProtection ''
          ## Enable XSS protection of the browser.
          ## May be unnecessary when CSP is configured properly (see above)
          add_header X-XSS-Protection "1; mode=block";
        ''}

        ## This might create errors
        proxy_cookie_path / "/; secure; HttpOnly; SameSite=strict";
      '';
    };

    security.acme = {
      acceptTerms = true;
      defaults.email = "niols@niols.fr";
    };
  };
}
