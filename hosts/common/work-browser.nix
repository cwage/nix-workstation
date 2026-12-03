# Open links from work-only apps in the work Brave profile.
#
# Both Brave profiles share one browser process, so a bare `brave <url>` (what
# the default https handler runs) lands in whichever profile was used last.
# This wraps Slack so its xdg-open sends http(s) links to the work profile
# with --profile-directory, and hands everything else (files, mailto:, slack://)
# to the real xdg-open.
#
# The override goes on the package, not a ~/bin wrapper: slack.desktop runs
# the absolute store path, and wrapProgram replaces that same bin/slack. The
# nixpkgs wrapper only appends xdg-utils to PATH so it can be overridden this
# way.
#
# Per-app routing can't tell two Slack workspaces apart. If a second work
# context ever needs its own profile, route by awesome context or URL instead.

{ config, lib, pkgs, ... }:

let
  cfg = config.workBrowser;

  xdgOpenShim = pkgs.writeShellScriptBin "xdg-open" ''
    case "$1" in
      http://*|https://*)
        # `brave` from PATH so ~/bin/brave's HiDPI flag applies if this
        # call is what starts the browser.
        exec brave --profile-directory=${lib.escapeShellArg cfg.braveProfile} "$@"
        ;;
    esac
    exec ${pkgs.xdg-utils}/bin/xdg-open "$@"
  '';
in
{
  options.workBrowser.braveProfile = lib.mkOption {
    type = lib.types.str;
    example = "Profile 1";
    description = ''
      Directory name (not display name) of the work profile under
      ~/.config/BraveSoftware/Brave-Browser. The display name can be renamed
      in Brave without changing this.
    '';
  };

  config.nixpkgs.overlays = [
    (final: prev: {
      slack = prev.slack.overrideAttrs (old: {
        postFixup = (old.postFixup or "") + ''
          wrapProgram $out/bin/slack --prefix PATH : ${xdgOpenShim}/bin
        '';
      });
    })
  ];
}
