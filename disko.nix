{
  # see https://github.com/nix-community/disko/blob/master/docs/quickstart.md
  # https://github.com/nix-community/disko/tree/master/example
  disko.devices = {
    disk = {
      xvda = {
        type = "disk";
        # linux device names (e.g. "sda" from /dev/sda) are not guaranteed to be stable
        # upon reboot they can be ordered differently, such that what used to be /dev/sda
        # can now be /dev/sdb (or whatever)
        #
        # hypervisor virtual disks, e.g. /dev/xvda, /dev/vda, etc, ARE stable
        # if your target device is one of those, use it directly, like:
        #
        #     device = "/dev/xvda"
        #
        # otherwise to guarantee stable device targets use /dev/disk/by-id/... whenever
        # possible. to do this, first find the desired disk using:
        #
        #     lsblk -o NAME,MODEL,MOUNTPOINT
        #
        # then to go from a device name, like /dev/nvme0n1, to a udev device ID:
        #
        #     udevadm test /sys/class/block/nvme0n1 2>&1 | grep -i DEVLINKS
        #
        # you want /by-id/, NOT /by-diskseq/, /by-path/, etc
        device = "/dev/xvda";
        content = {
          type = "gpt";
          partitions = {
            # nix attribute sets are sorted alphabetically
            # we want boot to be /dev/xvda1 and root to be /dev/xvda2
            # it would have done that anyway because that happens to be the sorting order
            # but we'll use priority to explicitly set the partition order instead
            boot = {
              priority = 1;
              size = "1M";
              type = "EF02";
            };
            root = {
              priority = 2;
              size = "100%";
              content = {
                type = "filesystem";
                format = "ext4";
                mountpoint = "/";
              };
            };
          };
        };
      };
    };
  };
}
