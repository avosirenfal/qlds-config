{ pkgs, ... }:
let
  # -------------
  # Commands
  # -------------
  #    manage service:   systemctl start/stop/restart/etc qlds
  #    view logs:        journalctl -I -u qlds | less
  #    interactive:      qlds-cli
  #    initial install:  qlds-update
  #     (or update)

  # -------------
  # qlds-update
  # -------------
  # To update or download a game Steam requires interactivity for the sake
  # of two-factor through Steam Guard. Steam also does not provide any
  # mechanism to allow for a NAR hash of a game or update ahead of time.
  #
  # For these reasons, Nix derivations are a poor fit for Steam-based services.
  #
  # Instead, this module provides an interactive `qlds-update` script which
  # will interactively run Steam and download the game to the desired path.
  #
  # `qlds-update` will not execute unless the qlds service is stopped.
  #
  # The qlds service will automatically start only when a download/update is
  # completed successfully.

  # -------------
  # qlds-cli
  # -------------
  # The qlds service logs all output to journalctl, but also provides an
  # interactive script `qlds-cli` for live tailing or inputting commands to
  # a live qlds instance.
  #
  # Upon invocation `qlds-cli` will spawn an interactive interface which may
  # be safely killed (ctrl+c) without affecting the underlying qlds service.
  #
  # You may view qlds output or input commands as if qlds had run naturally
  # from your current pty.

  # -------------
  # Technical Details
  # -------------
  # qlds-update removes a symlink at $activeLink if it exists. the qlds service
  # will not run until that symlink exists. the symlink is recreated only when
  # steamcmd successfully exits. qlds-update will not run if the qlds service
  # is currently started.
  #
  # qlds-cli uses a tmux instance with a "kiosk config" defined here, which
  # disables most shortcuts and creates a two pane layout. one pane is used for
  # tailing journalctl, the other is used for input. the input pane uses the
  # gnu utility rlwrap for command history, cursor movement, etc
  #
  # input is provided to qlds via a pipe that lives at $pipePath, however,
  # like many dedicated servers qlds will close input when started if it's not
  # attached to a real pty. qlds is therefore wrapped in an unbuffered
  # gnu `script -q -e -f -c ...` instance. script is normally used to record
  # terminal history, and creates a pty for that purpose. this pty keeps qlds
  # from closing input. script echoes stdin, which goes to journalctl. we send
  # the """terminal history""" to /dev/null!
  #
  # qlds writes some files into its +fs_homepath, which is also where it reads
  # its configuration from. we use an overlayfs created imperatively by the
  # systemd service to isolate the config directory from being written

  # where steam installs to (immutable)
  realDir = "/var/lib/qlds/server-install";
  # symlink path which points to realDir
  activeLink = "/var/lib/qlds/active-server";
  # input pipe for the active server process;
  pipePath = "/var/lib/qlds/server.input";
  # overlayfs lowerdir: this is where the qlds configs live
  # here it points to ./qlconfig in our Nix repository, which will automatically
  # be copied into the immutable Nix store since we referenced it here
  # it could instead be a mutable directory instead, managed imperatively
  lowerDir = "${./qlconfig}"; # "/var/lib/qlds/data";
  # overlay fs workdir
  workDir = "/var/lib/qlds/.workdir";
  # overlay fs upperdir
  upperDir = "/var/lib/qlds/.upperdir";
  # overlayfs merged
  dataPath = "/var/lib/qlds/server-overlay";

  updateScript = pkgs.writeShellScriptBin "qlds-update" ''
    if [ "$#" -ne 1 ]; then
        echo "Usage: qlds-update <steam_username>"
        exit 1
    fi

    if systemctl is-active --quiet qlds.service; then
        echo "Error: qlds.service is currently running."
        echo "run 'systemctl stop qlds' before updating."
        exit 1
    fi

    USERNAME=$1

    echo "Removing active symlink..."
    rm -f ${activeLink}

    echo "Starting SteamCMD..."
    if ${pkgs.steamcmd}/bin/steamcmd \
      +force_install_dir ${realDir} \
      +login "$USERNAME" \
      +app_update 349090 validate \
      +quit; then
        echo "Update successful. Linking active server..."
        ln -sfn ${realDir} ${activeLink}
    else
        echo "Update failed. Check SteamCMD output."
        exit 1
    fi
  '';

  startScript = pkgs.writeShellScriptBin "qlds-start" ''
    cd ${activeLink}
    exec ${pkgs.steam-run}/bin/steam-run ./run_server_x64.sh \
      +set fs_basepath ${activeLink} \
      +set fs_homepath ${dataPath} \
      +set net_strict 1 \
      +set net_port 27960 \
      +exec server.cfg
  '';

  cliScript = pkgs.writeShellApplication {
    name = "qlds-cli";
    runtimeInputs = with pkgs; [
      tmux
      systemd
      rlwrap
      bash
      coreutils
    ];
    text = ''
      SOCKET="qlds-socket-$$"
      SESSION="qlds-console"
      TMUX_CONF=$(mktemp)

      COLS=$(tput cols)
      LINES=$(tput lines)

      cat > "$TMUX_CONF" << 'EOF'
      # unbind all user shortcuts and disable prefix so user won't hit tmux commands by accident
      unbind-key -a
      set-option -g prefix None
      set-option -g status off

      set-option -g history-limit 50000

      # kiosk: if any pane exits (ctrl+c), kill the whole session
      set-hook -g pane-exited 'kill-session'

      # on window resized set pane 1 (-t 1) to one line of vertical height (-y 1)
      set-hook -g client-resized 'resize-pane -t 1 -y 1'

      # --- KEYBOARD SCROLL CONTROLS ---
      # if pane 0 is in copy mode, send pgup. Otherwise, enter copy-mode with auto-exit (-e) and instantly page up (-u).
      bind-key -n PageUp if-shell -F -t 0 '#{pane_in_mode}' 'send-keys -t 0 -X page-up' 'copy-mode -e -u -t 0'

      # pgdwn only does something if pane 0 is in copy mode. it will auto-exit when it hits the bottom
      bind-key -n PageDown if-shell -F -t 0 '#{pane_in_mode}' 'send-keys -t 0 -X page-down' ""

      # home: jump to the top of scrollback
      bind-key -n Home if-shell -F -t 0 '#{pane_in_mode}' 'send-keys -t 0 -X history-top' 'copy-mode -e -t 0 ; send-keys -t 0 -X history-top'

      # end: jump to scrollback bottom, exit copy-mode, resume tail
      bind-key -n End if-shell -F -t 0 '#{pane_in_mode}' 'send-keys -t 0 -X cancel' ""

      # escape does the same
      bind-key -n Escape if-shell -F -t 0 '#{pane_in_mode}' 'send-keys -t 0 -X cancel' ""

      # --- MOUSE SUPPORT ---
      set-option -g mouse on

      # kiosk: force focus to stay on the bottom prompt (pane 1)
      bind-key -n MouseDown1Pane select-pane -t 1
      bind-key -n MouseDrag1Pane select-pane -t 1

      # root mouse bindings (catches scrollwheel when pane 0 is NOT in copy mode, or mouse is over pane 1)
      bind-key -n WheelUpPane if-shell -F -t 0 '#{pane_in_mode}' \
        'send-keys -t 0 -X scroll-up ; send-keys -t 0 -X scroll-up ; send-keys -t 0 -X scroll-up ; select-pane -t 1' \
        'copy-mode -e -t 0 ; send-keys -t 0 -X scroll-up ; send-keys -t 0 -X scroll-up ; send-keys -t 0 -X scroll-up ; select-pane -t 1'

      bind-key -n WheelDownPane if-shell -F -t 0 '#{pane_in_mode}' \
        'send-keys -t 0 -X scroll-down ; send-keys -t 0 -X scroll-down ; send-keys -t 0 -X scroll-down ; select-pane -t 1' \
        ""

      # copy-mode overrides (catches scrollwheel when pane 0 is in copy mode and mouse is over it)
      # tmux's built-in defaults for these include 'select-pane', which steals focus so we override it here
      bind-key -T copy-mode WheelUpPane send-keys -t 0 -X scroll-up \; send-keys -t 0 -X scroll-up \; send-keys -t 0 -X scroll-up \; select-pane -t 1
      bind-key -T copy-mode WheelDownPane send-keys -t 0 -X scroll-down \; send-keys -t 0 -X scroll-down \; send-keys -t 0 -X scroll-down \; select-pane -t 1

      # same overrides for vi-mode in case that was ever supported...
      bind-key -T copy-mode-vi WheelUpPane send-keys -t 0 -X scroll-up \; send-keys -t 0 -X scroll-up \; send-keys -t 0 -X scroll-up \; select-pane -t 1
      bind-key -T copy-mode-vi WheelDownPane send-keys -t 0 -X scroll-down \; send-keys -t 0 -X scroll-down \; send-keys -t 0 -X scroll-down \; select-pane -t 1
      EOF

      # clean up when we exit
      trap '
        tmux -L "$SOCKET" kill-session -t "$SESSION" 2>/dev/null || true
        rm -f "$TMUX_CONF"
      ' EXIT INT TERM

      # start an isolated tmux sesssion with the exact terminal dimensions
      tmux -L "$SOCKET" -f "$TMUX_CONF" new-session -d -x "$COLS" -y "$LINES" -s "$SESSION" 'journalctl -u qlds -I -f -n 1000 --output=cat'

      # split the window for the prompt pane + scrollback pane
      tmux -L "$SOCKET" split-window -v -l 2 "rlwrap -H /dev/null bash -c '
        while tput clear && read -r -p \"qlds> \" cmd; do
          if [ -n \"\$cmd\" ]; then
            if [ \"\$cmd\" = \"quit\" ] || [ \"\$cmd\" = \"exit\" ]; then
              break
            fi
            echo \"\$cmd\" > ${pipePath}
          fi
        done
      '"

      tmux -L "$SOCKET" attach-session -t "$SESSION"
    '';
  };
in
{
  environment.systemPackages = with pkgs; [
    steamcmd
    updateScript
    # startScript
    cliScript
  ];

  # quake live ports
  networking.firewall.allowedTCPPorts = [
    27960
    28960
  ];
  networking.firewall.allowedUDPPorts = [ 27960 ];

  users.users.qlds = {
    isSystemUser = true;
    group = "qlds";
    home = "/var/lib/qlds";
    createHome = true;
    shell = pkgs.bashInteractive;
  };
  users.groups.qlds = { };

  systemd.services.qlds = {
    description = "Quake Live Dedicated Server";
    wantedBy = [ "multi-user.target" ];
    after = [ "network.target" ];

    unitConfig.ConditionPathExists = "${activeLink}/run_server_x64.sh";

    serviceConfig = {
      User = "qlds";
      Group = "qlds";
      WorkingDirectory = "/var/lib/qlds";

      ExecStartPre = [
        "+${pkgs.coreutils}/bin/mkdir -p ${lowerDir}"
        "+${pkgs.coreutils}/bin/mkdir -p ${upperDir}/baseq3"
        "+${pkgs.coreutils}/bin/mkdir -p ${workDir}"
        "+${pkgs.coreutils}/bin/mkdir -p ${dataPath}"

        "+${pkgs.coreutils}/bin/chown -R qlds:qlds ${upperDir} ${workDir} ${dataPath}"

        "+${pkgs.util-linux}/bin/mount -t overlay overlay -o lowerdir=${lowerDir},upperdir=${upperDir},workdir=${workDir} ${dataPath}"

        "${pkgs.coreutils}/bin/rm -f ${pipePath}"
        "${pkgs.coreutils}/bin/mkfifo ${pipePath}"
      ];

      ExecStart = "${pkgs.bash}/bin/bash -c 'exec ${pkgs.util-linux}/bin/script -q -e -f -c \"${startScript}/bin/qlds-start\" /dev/null <> ${pipePath}'";

      ExecStopPost = "-+${pkgs.util-linux}/bin/umount ${dataPath}";

      Restart = "always";
      RestartSec = "10s";
    };
  };
}
