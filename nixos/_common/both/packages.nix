{
  config,
  pkgs,
  inputs,
  ...
}:

{
  imports = [
    inputs.nix-index-database.nixosModules.default
  ];

  environment.systemPackages = config.x_niols.commonPackages;

  users.users.root.packages = with pkgs; [
    busybox # for partprobe
    gptfdisk # for sgdisk
    smartmontools # for smartctl
  ];

  programs.nix-index-database.comma.enable = true;
}
