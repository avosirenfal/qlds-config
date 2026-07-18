{
  config,
  pkgs,
  lib,
  inputs,
  ...
}:
{
  nix.settings = {
    experimental-features = [
      "nix-command"
      "flakes"
    ];

    trusted-users = [
      "root"
      "@wheel"
    ];

    auto-optimise-store = true;
  };

  nix.optimise.automatic = true;

  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 30d";
  };

  nixpkgs.config.allowUnfree = true;

  # make ad-hoc commands (`nix shell nixpkgs#foo`, `nix run nixpkgs#bar`)
  # resolve `nixpkgs` to the exact revision pinned by this flake, rather
  # than whatever channel the machine happens to have registered
  nix.registry.nixpkgs.flake = inputs.nixpkgs;

  # same idea for legacy `nix-shell -p foo` / `<nixpkgs>`
  nix.nixPath = [ "nixpkgs=${inputs.nixpkgs}" ];
}
