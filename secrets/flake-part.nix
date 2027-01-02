{
  inputs,
  lib,
  ...
}:

let
  inherit (lib)
    elem
    mkOption
    types
    concatMapAttrs
    optionalAttrs
    removeSuffix
    ;

  secrets = import ./secrets.nix;
  machines = import ../machines.nix;

  commonModule =
    { config, osConfig, ... }:
    {
      options.x_niols.agePublicKey =
        mkOption ({
          description = ''
            The public key that will allow decrypting secrets. It will be used
            to filter Age secrets and only keep the relevant ones. Defaults to
            `keys.machines.<device name>` on NixOS configurations and
            `keys.homes.<device name>-<user name>` on Home configurations where
            Home Manager is handled by NixOS module. It is mandatory for standalone
            Home configurations.
          '';
          type = types.str;
        })
        // (
          if !(config ? home) then
            ## NixOS configuration
            { default = machines.all.${config.x_niols.thisMachinesName}.ageKey; }
          else if osConfig != null then
            ## Home configuration where HM comes from NixOS module
            { default = machines.all.${osConfig.x_niols.thisMachinesName}.userAgeKeys.${config.home.username}; }
          else
            { }
        );

      ## Inject existing secrets into the configurations. Agenix will try to
      ## decrypt all secrets that are in `config.age.secrets`, so we need to
      ## filter out the ones that the machine will not be able to decrypt.
      config.age.secrets = concatMapAttrs (
        name: secret:
        optionalAttrs (elem config.x_niols.agePublicKey secret.publicKeys) ({
          ${removeSuffix ".age" name}.file = ./. + "/${name}";
        })
      ) secrets;
    };

in
{
  flake = {
    inherit secrets;

    nixosModules.secrets = {
      imports = [
        inputs.agenix.nixosModules.default
        commonModule
      ];

      age.identityPaths = [ "/etc/age/host_key" ];
    };

    homeModules.secrets =
      { config, ... }:
      {
        imports = [
          inputs.agenix.homeManagerModules.default
          commonModule
        ];

        age.identityPaths = [ "${config.home.homeDirectory}/.config/age/home_key" ];

        ## By default, `age.secretsDir` is `$XDG_RUNTIME_DIR/agenix`, with the
        ## variable actually in the string. This works in some places, but not
        ## everywhere; we prefer this hardcoded absolute path.
        age.secretsDir = "${config.home.x_niols.xdgRuntimeDir}/agenix";
      };
  };
}
