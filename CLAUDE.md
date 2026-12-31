# NixOS Workstation - Project Guide

## Goal
This repo is a **temporary standalone** NixOS config for cwage's laptops, migrated from the Ansible-based setup at ~/git/cwage/thinkpad. The primary goal is to eventually fold this into the **homelab monorepo** (https://github.com/cwage/homelab) per https://github.com/cwage/homelab/issues/133, where it will coexist alongside Proxmox VM configs, with hosts like `thinkpad/` and `workstation/` using Home Manager for user-level config.

Everything done here should be structured with that integration in mind — keep configs modular, avoid hard-coding host-specific assumptions where possible, and follow the target structure outlined in the homelab issue.

## Hosts
- `darterpro` — System76 Darter Pro (darp11-b). Current daily machine; Smallstep work laptop.
- `macbookpro` — MacBookPro16,1 (Apple T2), dual-boots Ubuntu.
- `thinkpad` — ThinkPad T580. Dead hardware; config kept for reference.

## Build & Deploy
```bash
sudo nixos-rebuild switch --flake .#<host>
```

## Architecture
- `flake.nix` — Entry point, defines inputs (nixpkgs, home-manager, dotfiles) and one `mkHost` entry per machine
- `hosts/<host>/` — Host-specific config (default.nix, configuration.nix, hardware-configuration.nix)
- `hosts/common/` — `default.nix` is the shared desktop every host imports. Optional feature sets are sibling modules imported per host: `homelab.nix` (WireGuard + NFS), `gaming.nix`, `sdr.nix`, `android.nix`, `kinesis.nix` (external keyboard remaps), `step-agent.nix` (vendored from Smallstep; don't edit in place), `smallstep-lab.nix` (unprivileged ports from 80 for rootless Docker + lab hostnames in `/etc/hosts`). Put new host-agnostic-but-optional things in their own module here rather than growing `default.nix`.
- Dotfiles managed via a separate flake at ~/git/cwage/dotfiles, imported as a Home Manager module. It selects `.Xresources.<hostname>` / `.xsession.<hostname>` by hostname, so **every new host needs those two files added there**.

## Migration Notes (from ansible)
- **No music production.** The old ansible config had JACK/ardour/fluidsynth for audio production — this is no longer a goal. Standard desktop audio (pipewire + pulse + alsa) is sufficient.
- **Build dependencies (libssl-dev, etc.) belong in per-project devShells**, not in global system packages.
- **Pinned binaries** (Bitwarden CLI, VS Launcher, r2modman, Proton Mail Bridge) are handled separately from standard system packages.
- **ufw is unnecessary** — NixOS has networking.firewall built-in.

## Updating Packages
The system tracks the stable NixOS release (`nixos-26.11`), with Home Manager on the matching `release-26.11` branch. The two must always move together. The `unstableOverlay` in `flake.nix` supplies `claude-code`, `codex`, and `step-agent` from `nixos-unstable`. Add packages that need faster updates to that overlay and keep the base system on stable. All inputs are pinned via `flake.lock`. To update:

```bash
# Update all flake inputs (nixpkgs, nixpkgs-unstable, home-manager, dotfiles)
nix flake update

# Or update only the unstable-sourced packages
nix flake update nixpkgs-unstable

# Or update only the stable base
nix flake update nixpkgs

# Then rebuild to apply
sudo nixos-rebuild switch --flake .#<host>
```

Nothing changes on your running system until you rebuild. If something breaks after a rebuild:
```bash
sudo nixos-rebuild switch --flake .#<host> --rollback
```

The `--flake .#<host>` is **required** even for rollback. Without it,
`nixos-rebuild` falls through to the legacy `<nixpkgs/nixos>` NIX_PATH lookup
(which this flake-based setup doesn't have configured) and errors out *before*
it ever reaches the rollback logic. The rollback itself doesn't rebuild
anything — it just re-activates a previous system closure that's already in
the Nix store — but the tool still wants to evaluate the flake to figure out
which version of `nixos-rebuild` to re-exec as.

### Emergency rollback (when `nixos-rebuild` itself won't evaluate)

If even the command above fails (e.g. the flake doesn't evaluate at all, or
something in the toolchain is broken), bypass `nixos-rebuild` and switch the
system profile directly. The previous generation's closure is in the store,
so this is fast and offline:

```bash
# 1. List generations to pick the prior one
sudo nix-env --list-generations -p /nix/var/nix/profiles/system | tail -5

# 2. Switch the profile pointer to that generation number
sudo nix-env --switch-generation <N> -p /nix/var/nix/profiles/system

# 3. Activate it
sudo /nix/var/nix/profiles/system/bin/switch-to-configuration switch
```

Same effect as `--rollback`, but with zero evaluation needed. Final fallback
beyond this: reboot and select a previous generation from the GRUB menu.

To get a newer version of one package, first add it to `unstableOverlay`. If even unstable is too old, use an overlay in `flake.nix` to override that package's version and hash.

## Conventions
- Keep changes scoped and modular; avoid monolithic configs.
- The user prefers to handle git commits and PRs. Don't commit or push without being asked.
- When suggesting system commands (rebuilds, deploys), prefer telling the user the command rather than running it automatically.

## Debugging defaults / unwanted behavior

When diagnosing unwanted default behavior in NixOS or any well-established
ecosystem (systemd, pipewire, X11, etc.), there are two phases — and they have
different right-tools:

1. **Identify the responsible component.** First-principles investigation
   (mute layers one at a time, capture events with `pactl subscribe` / `pw-mon`
   / `journalctl -f`, find the actual process/module emitting the behavior) is
   the right approach here. Don't shortcut this; the wrong component leads to
   wrong fixes.

2. **Look up the known knob — DO NOT reverse-engineer config syntax.** Once
   a specific component is named (e.g. `libpipewire-module-x11-bell`), STOP
   guessing. Search `"how to disable X in nixos"`, check the NixOS Wiki, the
   upstream project's docs, NixOS Discourse. Most common annoyances have
   documented one-line fixes. Guessing at config syntax based on partial recall
   (e.g. trying `flags = [ disabled ]`, env-var workarounds, custom drop-ins)
   wastes a lot of time and risks brittle hacks when a clean documented option
   already exists.

Pattern to avoid: spending an hour layering speculative fixes on top of each
other when 30 seconds of web search would have surfaced the canonical answer.
Rebuilding packages, patching modules, or shipping custom systemd overrides
should be **fallbacks** when no documented option exists, never first moves.
