{
  config,
  pkgs,
  lib,
  ...
}:
{
  networking.networkmanager.enable = true;
  networking.hostName = "quakelive";

  boot.loader.grub = {
    enable = true;
  };

  # most hosts will have DHCP but not all do
  # uncomment this if needed, make sure to also set the correct
  # interface name (eth0, en0, enp0, enX0, etc)
  networking = {
    # useDHCP = false;
    # interfaces.enX0 = {
    #   ipv4.addresses = [
    #     {
    #       address = "ip.goes.here.lol";
    #       prefixLength = 24; # 255.255.255.0
    #     }
    #   ];
    # };
    # defaultGateway = "whatever.whatever.whatever.whatever";
    nameservers = [
      "8.8.8.8"
      "1.1.1.1"
    ];
  };

  services.openssh = {
    enable = true;
    settings.PermitRootLogin = "prohibit-password";
  };

  users.users.root.openssh.authorizedKeys.keys = [
    builtins.throw
    "you forgot to add your SSH key, dummy!"
    # add your SSH key here
    # "ssh-ed25519 YOURSSHKEYHERE someone@somewhere"
  ];

  environment.systemPackages = [
    pkgs.git
  ];

  system.stateVersion = "26.11";
}
