{
  config,
  lib,
  machines,
  ...
}:

let
  inherit (lib)
    mkIf
    toFile
    ;

  authKeys = toFile "uptermd-authorized-keys" machines.sshKeys.niols;

in
{
  config = mkIf (config.x_niols.thisMachinesName == "orianne") {
    services.uptermd = {
      enable = true;
      openFirewall = true;
      extraFlags = [
        "--authorized-keys"
        authKeys
      ];
    };
  };
}
