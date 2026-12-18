{
  description = "NixOS workstation configuration";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";

    # Fast-moving packages (coding agents that need frequent updates for new
    # model support) come from unstable via unstableOverlay below, as does
    # step-agent, which 26.05 doesn't have. Everything else stays on the stable
    # release above.
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";

    home-manager = {
      # Must match the nixpkgs release branch above.
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    dotfiles = {
      url = "github:cwage/dotfiles";
      flake = true;
    };

    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Apple T2 hardware support (patched apple-bce kernel, Wi-Fi/BT firmware,
    # audio profiles, touchbar, suspend params) for the macbookpro host.
    # TEMP: pinned to NixOS/nixos-hardware#1934 (rebased T2 patches for 6.18.55+).
    # Revert to github:NixOS/nixos-hardware once that PR merges.
    nixos-hardware.url = "github:soopyc/nixos-hardware/7082b484432124bd8d53790a11b808429b73fb6b";

    # QEMU/KVM + swtpm + xorriso on PATH and UEFI firmware at a stable path,
    # for booting throwaway TPM-equipped VMs. Packages only, no services. Its
    # NixOS module builds from the host's pkgs; see the repo's README.
    qemu-vtpm = {
      url = "github:cwage/qemu-vtpm";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { self, nixpkgs, nixpkgs-unstable, home-manager, dotfiles, nix-index-database, nixos-hardware, qemu-vtpm, ... }:
  let
    system = "x86_64-linux";
    pkgs = nixpkgs.legacyPackages.${system};
    unstableOverlay = (final: prev:
      let
        unstable = import nixpkgs-unstable {
          inherit system;
          config = prev.config; # carry allowUnfree etc. from the host config
        };
      in {
        claude-code = unstable.claude-code;
        codex = unstable.codex;
        step-agent = unstable.step-agent; # not packaged in 26.05
      });
  in
  {
    packages.${system} = {
      agentpen = pkgs.callPackage ./pkgs/agentpen.nix { };
      linear-cli = pkgs.callPackage ./pkgs/linear-cli.nix { };
      ntn = pkgs.callPackage ./pkgs/ntn.nix { };
    };

    nixosConfigurations =
      let
        # Shared host scaffolding: overlays, the host module, nix-index, and
        # home-manager wiring. Per-host specifics live in hosts/<hostname>;
        # extraModules adds hardware modules (e.g. nixos-hardware apple-t2).
        mkHost = { hostname, extraModules ? [ ] }: nixpkgs.lib.nixosSystem {
          inherit system;
          # Lets host modules (e.g. hosts/thinkpad/smallstep.nix) import the
          # dotfiles home-manager module for additional users.
          specialArgs = { inherit dotfiles; };
          modules = [
            { nixpkgs.overlays = [ unstableOverlay ]; }
            ./hosts/${hostname}
            nix-index-database.nixosModules.nix-index
            home-manager.nixosModules.home-manager
            {
              # Codex only reads AGENTS.md from the project root down, and the
              # root defaults to the nearest .git, so the layered rules in
              # ~/git/cwage and ~/git/smallstep would never load. Use a marker
              # file in those directories as the root instead. This is the
              # system config layer; ~/.codex/config.toml stays unmanaged
              # because Codex writes to it.
              environment.etc."codex/config.toml".text = ''
                project_root_markers = [".codex-root"]
              '';

              home-manager.useGlobalPkgs = true;
              home-manager.useUserPackages = true;
              home-manager.users.cwage = { pkgs, config, ... }: {
                imports = [ dotfiles.homeManagerModules.default ];
                home.stateVersion = "24.05";
                # Agent config lives in the private cwage/ai repo; see its
                # README for what links where. Out-of-store so edits are live.
                home.file.".claude/CLAUDE.md".source =
                  config.lib.file.mkOutOfStoreSymlink "/home/cwage/git/cwage/ai/rules/core.md";
                home.file.".codex/AGENTS.md".source =
                  config.lib.file.mkOutOfStoreSymlink "/home/cwage/git/cwage/ai/rules/core.md";
                home.file.".claude/output-styles".source =
                  config.lib.file.mkOutOfStoreSymlink "/home/cwage/git/cwage/ai/claude/output-styles";
                home.file."git/cwage/CLAUDE.md".source =
                  config.lib.file.mkOutOfStoreSymlink "/home/cwage/git/cwage/ai/rules/personal.md";
                home.file."git/cwage/AGENTS.md".source =
                  config.lib.file.mkOutOfStoreSymlink "/home/cwage/git/cwage/ai/rules/personal.md";
                home.file."git/cwage/.codex-root".text =
                  "Codex project root marker; see /etc/codex/config.toml.\n";
              };
            }
          ] ++ extraModules;
        };
      in
      {
        thinkpad = mkHost { hostname = "thinkpad"; };

        # System76 Darter Pro (darp11-b). Stock kernel handles all of its
        # hardware, so no nixos-hardware module; host options live in
        # hosts/darterpro. qemu-vtpm is here for the Smallstep VM lab tooling.
        darterpro = mkHost {
          hostname = "darterpro";
          extraModules = [ qemu-vtpm.nixosModules.default ];
        };

        # MacBookPro16,1 (Apple T2). apple-t2 brings the patched kernel,
        # firmware, audio, touchbar and suspend params; host options live in
        # hosts/macbookpro.
        macbookpro = mkHost {
          hostname = "macbookpro";
          extraModules = [ nixos-hardware.nixosModules.apple-t2 ];
        };
      };
  };
}
