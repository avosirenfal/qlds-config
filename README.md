A NixOS flake configured for the Quake Live dedicated server. This repository is heavily commented for anyone new to Nix, but does not serve as a [wholly contained manual](https://nixos.org/manual/nixos/stable/#sec-installation) for first time NixOS users.

- Quake's game server config files (not Nix) live in [./qlconfig/baseq3](./qlconfig/baseq3)
- Nix config for qlds and related tools in [./qlds.nix](./qlds.nix)
- Disk configuration in [./disko.nix](./disko.nix) using [Disko](https://github.com/nix-community/disko)
