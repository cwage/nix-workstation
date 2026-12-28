# Notify interactive Bash users when a newer stable NixOS release is out.
{ config, pkgs, ... }:

let
  name = "nixos-release-notifier";
  # Key the cache by release so upgrades silence old notices immediately.
  release = config.system.nixos.release;
  notice = "/var/cache/${name}/${release}";
in
{
  users.groups.${name} = { };
  users.users.${name} = {
    isSystemUser = true;
    group = name;
  };

  systemd.timers.${name} = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnActiveSec = "1min";
      OnCalendar = "daily";
      Persistent = true;
    };
  };

  systemd.services.${name} = {
    description = "Check for a newer stable NixOS release";
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    serviceConfig = {
      Type = "oneshot";
      User = name;
      CacheDirectory = name;
      ProtectSystem = "strict";
      ProtectHome = true;
      NoNewPrivileges = true;
    };
    # Only publish a complete, validated result. Keep the last notice when offline.
    script = ''
      set -euo pipefail
      cd "$CACHE_DIRECTORY"
      ${pkgs.curl}/bin/curl -fsS --max-time 20 https://endoflife.date/api/v1/products/nixos/ |
        ${pkgs.jq}/bin/jq -er --arg current '${release}' '
          (now | strftime("%Y-%m-%d")) as $today
          | .result.releases
          | map(select((.name | test("^[0-9]{2}[.][0-9]{2}$")) and (.releaseDate | type == "string") and .releaseDate <= $today))
          | (max_by(.name).name) as $latest
          | (map(select(.name == $current))[0].eolFrom) as $eol
          | if ($eol | test("^[0-9]{4}-[0-9]{2}-[0-9]{2}$") | not) then error("Invalid EOL date")
            elif $latest > $current then
              (if $today > $eol then "ended" else "end" end) as $verb
              | "NixOS \($latest) available. \($current) security updates \($verb) \($eol)."
            else "" end
        ' > ${release}.new
      mv ${release}.new ${release}
    '';
  };

  programs.bash.interactiveShellInit = ''
    if [[ $- == *i* && -r ${notice} ]]; then
      if IFS= read -r _nixos_notice < ${notice} && [[ -n $_nixos_notice ]]; then
        printf '%s\n' "$_nixos_notice" >&2
      fi
      unset _nixos_notice
    fi
  '';
}
