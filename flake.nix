{
  description = "Quake Live NixOS Flake";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{
      self,
      nixpkgs,
      disko,
    }:
    {
      nixosConfigurations.quakelive = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        specialArgs = { inherit inputs; };
        modules = [
          disko.nixosModules.disko

          # filesystems are defined declaratively with disko
          ./disko.nix

          # hardware configuration is automatically generated
          # it contains kernel modules, etc specific to your hardware
          # generate during installation via...
          #     nixos-generate-config --no-filesystems --root /mnt
          ./hardware-configuration.nix

          ./nix-settings.nix
          ./configuration.nix
          ./qlds.nix
        ];
      };
    };
}
