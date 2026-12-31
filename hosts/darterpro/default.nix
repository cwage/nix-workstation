# System76 Darter Pro (darp11-b) host configuration
{ config, lib, pkgs, ... }:

{
  imports = [
    ./configuration.nix
    ../common/work-browser.nix
    ../common/step-agent.nix
    ../common/smallstep-lab.nix
  ];

  networking.hostName = "darterpro";

  # "Profile 1" is the work Brave profile; Slack links open there.
  workBrowser.braveProfile = "Profile 1";

  # Smallstep device agent. `settings` is left unset on purpose, so enrollment
  # is interactive: the service stays idle until
  # `sudo step-agent register <team>` writes /etc/step-agent/agent.yaml.
  services.step-agent.enable = true;

  # Same arrangement as macbookpro: this is the Smallstep machine, so the
  # tooling goes on the main account rather than a separate one, and awesome
  # splits personal/work into two tag contexts (see .config/awesome/rc.lua in
  # the dotfiles). The "work" profile leaves ~/.gitconfig.local unmanaged so
  # onboarding tooling can write to it. ~/.ssh/config is never a managed file
  # (`step ssh config` owns it); ssh.personalHosts links the personal hosts
  # into ~/.ssh/config.d/ and appends an Include for them if it's missing.
  home-manager.users.cwage = { config, ... }: {
    imports = [ ../common/smallstep-tools.nix ];
    dotfiles.profile = "work";
    dotfiles.ssh.personalHosts = true;
    # Work-only agent rules, picked up by every repo under ~/git/smallstep.
    home.file."git/smallstep/CLAUDE.md".source =
      config.lib.file.mkOutOfStoreSymlink "/home/cwage/git/cwage/ai/rules/work-smallstep.md";
    # Same for Codex; .codex-root makes this the Codex project root (see the
    # /etc/codex/config.toml note in flake.nix).
    home.file."git/smallstep/AGENTS.md".source =
      config.lib.file.mkOutOfStoreSymlink "/home/cwage/git/cwage/ai/rules/work-smallstep.md";
    home.file."git/smallstep/.codex-root".text =
      "Codex project root marker; see /etc/codex/config.toml.\n";
  };
}
