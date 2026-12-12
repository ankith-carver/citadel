# On-demand "SteamOS" game mode — Steam Big Picture via Valve's gamescope
# compositor, on the physical console, rendered by the iGPU. No VFIO, no
# passthrough, no change to how the VM works.
#
# This is a DELIBERATE amendment to "the host is an appliance, nothing
# else": LAN nights won the argument. The amendment is bounded — everything
# here is inert at boot; the machine stays a headless appliance until
# someone at the keyboard (or over SSH) runs:
#
#   game-mode start    # monitor lights up into Steam Big Picture
#   game-mode stop     # back to silent appliance
#
# Expectations: the Raphael iGPU (2 CU) is a display adapter that can be
# bullied into casual 720p-1080p/low gaming. CS2 LAN with colleagues: yes.
# Competitive frame rates: no — that upgrade path is a used dGPU for the
# HOST (still no passthrough), should it ever matter.
#
# Note: greetd owns tty1, so with game mode ON (or stopped) the emergency
# text console is Ctrl+Alt+F2 (tty2). The access ladder in
# docs/operations.md says the same.
{ config, lib, pkgs, ... }:

{
  # Steam is unfree. Bless ONLY Steam's own packages — the rest of the
  # system stays strictly free software.
  nixpkgs.config.allowUnfreePredicate =
    pkg:
    builtins.elem (lib.getName pkg) [
      "steam"
      "steam-unwrapped"
      "steam-original"
      "steam-run"
    ];

  programs.steam = {
    enable = true;
    # The Steam Deck / SteamOS experience: a `steam-gamescope` session that
    # boots straight into Big Picture. (This module also enables
    # hardware.graphics with 32-bit support by itself.)
    gamescopeSession.enable = true;
  };

  # The appliance never needed sound until now: pipewire for HDMI / USB
  # headset audio, rtkit so it can run realtime threads.
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
  };

  # greetd launches the Steam session directly as ankith on the console.
  # wantedBy forced empty = NEVER started at boot; `game-mode` is the only
  # way in. (Exiting Steam inside the session respawns it — that's greetd's
  # design; `game-mode stop` is how game night actually ends.)
  services.greetd = {
    enable = true;
    settings.default_session = {
      command = "steam-gamescope";
      user = "ankith";
    };
  };
  systemd.services.greetd.wantedBy = lib.mkForce [ ];
  # …and that alone is NOT enough: the greetd module also registers the
  # alias `display-manager.service`, and systemd's graphical.target has a
  # built-in `Wants=display-manager.service`. So greetd still auto-started
  # on every boot through the alias (found the hard way: first reboot after
  # deploying game mode booted straight into gamescope). Drop the alias;
  # a Wants= on a unit that doesn't exist is silently ignored, and
  # `game-mode` talks to greetd.service by its real name anyway.
  systemd.services.greetd.aliases = lib.mkForce [ ];

  environment.systemPackages = [
    (pkgs.writeShellScriptBin "game-mode" ''
      set -euo pipefail
      case "''${1:-}" in
        start)
          sudo systemctl start greetd
          echo "Game mode ON — Steam owns the monitor. End with: game-mode stop"
          ;;
        stop)
          sudo systemctl stop greetd
          echo "Game mode OFF — citadel is a headless appliance again."
          ;;
        *)
          echo "usage: game-mode start|stop" >&2
          exit 1
          ;;
      esac
    '')
  ];
}
