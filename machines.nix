let
  inherit (builtins)
    mapAttrs
    listToAttrs
    filter
    attrNames
    attrValues
    concatLists
    ;

  filterAttrs =
    f: x:
    listToAttrs (
      filter ({ name, value }: f name value) (
        map (name: {
          inherit name;
          value = x.${name};
        }) (attrNames x)
      )
    );

  ## The prefix of the IPs used for the internal WireGuard network. It can be
  ## anything within 10.x but we choose something fairly unique in the hope of
  ## avoiding conflicts with other networks.
  ##
  internalIpPrefix = "10.187.94.";
  internalPrefixLength = 24;

  ## Some metadata for the machines of this configuration. Machines
  ## can have a bunch of different IPs:
  ##
  ## - public IPs (fields `ipv4` and `ipv6`) are static IPs on the
  ##   public network, eg. IPs given for a VM by a cloud provider
  ##
  ## - “local” IPs are IPs on the local network, for instance in a
  ##   home 192.168.* network, or internally to a cloud provider
  ##
  ## - “internal” IPs are IPs in the WireGuard network that binds all
  ##   machines together; it is derived from `internalIpPrefix` and the
  ##   internal index of each machine.

  makeAll = mapAttrs (
    name: meta:
    meta
    // {
      inherit name;
      internalIp = "${internalIpPrefix}${toString meta.internalIndex}";
      internalIpCidr = "${internalIpPrefix}${toString meta.internalIndex}/${toString internalPrefixLength}";
    }
  );

  all = makeAll {
    ahlaya = {
      kind = "laptop";
      internalIndex = 4;

      ageKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIO4pjB2awsCuMa/qnmYvN9IlM6cW+3KBNEMTfCSmOXmv";
      userAgeKeys = {
        niols = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILGyPVhRxkhQn5KPrrb+oXaXnCLCwBQaYRq/7yVVjBbD";
        work = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJf135UBBJdHO+4fMGtuOUL1Epb+hVZvx10QRpwK2SOx";
      };
    };

    anastasia = {
      kind = "server";
      localIp = "192.168.1.11";
      localIpCidr = "192.168.1.11/24";
      internalIndex = 1;
      cores = 2;
      ageKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKwsTwZPO/8c4eY+5cBSo5ebMzhO7vFE022jEHTJsCWP";
      sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKwsTwZPO/8c4eY+5cBSo5ebMzhO7vFE022jEHTJsCWP";
    };

    gromit = {
      kind = "laptop";
      internalIndex = 5;
      ageKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKH+kHtoqGFH84oFXcxAf6D30ro7GiiB+vmJV97LAFyK";
      userAgeKeys.niols = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOhzt241Z4OL+rQ7GnLdDACbDRZSWRBCRoS6mjdz6IHp";
    };

    helga = {
      kind = "server";
      ipv4 = "188.245.212.11";
      ipv6 = "2a01:4f8:1c1c:42dc::1"; # in fact, we have the whole /64 subnet
      internalIndex = 2;
      cores = 2;
      ageKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEJ/uRv2CgOEl/5uh3KYHKWkjdVhV2d0vcxlnkbizmPT";
      sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEJ/uRv2CgOEl/5uh3KYHKWkjdVhV2d0vcxlnkbizmPT";
    };

    orianne = {
      kind = "server";
      ipv4 = "89.168.38.231";
      internalIndex = 3;
      cores = 2;
      ageKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBUAVk+u2veGt3xmwhsbNP8KVIcnnYmzoBbwswdIxKHO";
      sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBUAVk+u2veGt3xmwhsbNP8KVIcnnYmzoBbwswdIxKHO";
    };
  };

  homes = {
    headless-work.ageKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGig5cE4wVex/vWblgiE2WLoLrJg3VYILan66fjqU2OW";
  }
  // (listToAttrs (
    concatLists (
      attrValues (
        mapAttrs (
          machine: meta:
          attrValues (
            mapAttrs (user: key: {
              name = "${machine}-${user}";
              value.ageKey = key;
            }) (meta.userAgeKeys or { })
          )
        ) all
      )
    )
  ));

  sshKeys = {
    niols = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEElREJN0AC7lbp+5X204pQ5r030IbgCllsIxyU3iiKY";
    github-actions = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGABUFnP2eMV8NVMLzVw9cxl3HM5xjvIYq47IqAgb1N3";
  };
in
{
  inherit all homes sshKeys;
  laptops = filterAttrs (_: { kind, ... }: kind == "laptop") all;
  servers = filterAttrs (_: { kind, ... }: kind == "server") all;
}
