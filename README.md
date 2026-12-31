# nix-workstation

NixOS configuration for cwage's laptops, managed via flakes with Home Manager for dotfiles.

## Hosts

`<host>` in the commands below is one of:

| host | machine | notes |
| --- | --- | --- |
| `darterpro` | System76 Darter Pro (darp11-b) | current daily machine / Smallstep laptop; see [hosts/darterpro/INSTALL.md](hosts/darterpro/INSTALL.md) |
| `macbookpro` | MacBookPro16,1 (Apple T2) | dual-boots Ubuntu; see [hosts/macbookpro/INSTALL.md](hosts/macbookpro/INSTALL.md) |
| `thinkpad` | ThinkPad T580 | dead hardware, config kept for reference |

## Prerequisites

- Fresh NixOS install (USB boot, minimal ISO)
- Git available (`nix-shell -p git` if not yet installed)

## Bootstrap

Clone the required repos:

```bash
mkdir -p ~/git/cwage
cd ~/git/cwage
git clone git@github.com:cwage/nix-workstation.git
git clone git@github.com:cwage/dotfiles.git
git clone git@github.com:cwage/bin.git
```

Build and activate:

```bash
cd ~/git/cwage/nix-workstation
sudo nixos-rebuild switch --flake .#<host>
```

## Rebuilding after changes

### NixOS config changes (this repo)

Edit files in `hosts/thinkpad/` or `flake.nix`, then:

```bash
sudo nixos-rebuild switch --flake .#<host>
```

### Dotfiles changes

The `dotfiles` flake input points at `github:cwage/dotfiles`, so a plain `nix flake update dotfiles` only picks up changes that are already **pushed**. To test local, uncommitted edits in `~/git/cwage/dotfiles` first, override the input with a `path:` reference for that one rebuild:

```bash
cd ~/git/cwage/nix-workstation
sudo nixos-rebuild switch --flake .#<host> --override-input dotfiles path:/home/cwage/git/cwage/dotfiles --no-write-lock-file
```

- `path:` (not `git+file:`) is used so the dirty working tree is included, not just committed files.
- `--no-write-lock-file` keeps the override from being written into `flake.lock`; without the flag, `flake.lock` stays pointed at the GitHub revision anyway, but this avoids a root-owned edit to it.
- `sudo nixos-rebuild test ...` with the same flags works too if you don't want the test build added to the bootloader.

Once you're happy, commit and push the dotfiles, then update the lock to the pushed revision and rebuild normally:

```bash
cd ~/git/cwage/nix-workstation
nix flake update dotfiles
sudo nixos-rebuild switch --flake .#<host>
```

### Useful build variants

```bash
# Dry run - evaluate only, don't build or activate
nixos-rebuild dry-build --flake .#<host>

# Build without activating (test that it compiles)
nixos-rebuild build --flake .#<host>

# Build and activate, but don't add to bootloader (reverts on reboot)
sudo nixos-rebuild test --flake .#<host>

# Build and switch (activate + set as boot default)
sudo nixos-rebuild switch --flake .#<host>
```

## Updating packages

The system tracks the stable NixOS release (`nixos-26.11`), with Home Manager on the matching `release-26.11` branch. The `unstableOverlay` in `flake.nix` supplies `claude-code`, `codex`, and `step-agent` from `nixos-unstable`. Every input is pinned to a specific commit via `flake.lock`. Nothing changes on your running system until you rebuild.

```bash
# Update all flake inputs (nixpkgs, nixpkgs-unstable, home-manager, dotfiles)
nix flake update

# Or update only the unstable packages (e.g. to pick up a new claude-code)
nix flake update nixpkgs-unstable

# Or update only the stable base
nix flake update nixpkgs
```

To move another package to unstable, add it to `unstableOverlay` in `flake.nix`.

A routine update stays on the configured release. To change releases, follow [Moving to a new NixOS release](#moving-to-a-new-nixos-release).

### Previewing routine package updates

After updating `flake.lock`, build without activating, then use `nvd` to see a version diff (similar to `apt-get -s upgrade`):

```bash
nixos-rebuild build --flake ".#$(hostname)"
```

```bash
nvd diff /run/current-system result | less -R
```

To see *why* a package changed, `scripts/whatchanged.sh` takes each upgrade nvd lists (or the package names you pass it) and prints what on the system depends on it plus the nixpkgs commits between the old and new locked revisions that mention it, with PR links. The PR body is usually where the upstream changelog is linked. It compares `flake.lock` in HEAD against the working tree, so run it before committing the lock update:

```bash
scripts/whatchanged.sh            # every version change
scripts/whatchanged.sh boringssl  # one package
```

For a routine update, apply the reviewed changes and make them the boot default.

```bash
sudo nixos-rebuild switch --flake ".#$(hostname)"
```

To undo that switch, include the flake target so the rebuild tool can find this configuration.

```bash
sudo nixos-rebuild switch --rollback --flake ".#$(hostname)"
```

### Moving to a new NixOS release

Stable releases normally arrive around May and November. The [release notifier](hosts/common/release-notifier.nix) checks [endoflife.date](https://endoflife.date/nixos) about a minute after the timer starts and daily thereafter. When a newer stable release is available, each new interactive Bash shell shows the current release's support deadline. Shells only read the local cache, so the last notice remains available offline. To troubleshoot the check, inspect the service log.

```bash
journalctl -u nixos-release-notifier.service
```

Run these commands from the repo root on the workstation you are upgrading. Each hostname matches its flake output. If the new inputs are already locked and checked, start at **step 2**.

#### 1. Prepare the release branch

Read the [NixOS release notes](https://nixos.org/manual/nixos/stable/release-notes) and the target release's notes in the [Home Manager manual](https://nix-community.github.io/home-manager/). Check for changes affecting boot, the desktop and services with persistent data. Back up important data before upgrading.

On a feature branch, edit both inputs in `flake.nix` to use the same target version.

| Input | Branch pattern | Example |
| --- | --- | --- |
| `nixpkgs` | `nixos-YY.MM` | `nixos-26.11` |
| `home-manager` | `release-YY.MM` | `release-26.11` |

Leave `system.stateVersion` and `home.stateVersion` alone. They control compatibility defaults for existing installations. Keep the unstable input and unrelated pins unchanged unless a migration requires otherwise.

Refresh the changed inputs and review the lock diff for unrelated changes.

```bash
nix flake lock
```

```bash
git diff -- flake.nix flake.lock
```

Evaluate all hosts before building.

```bash
nix flake check --no-build --no-write-lock-file
```

#### 2. Build and review

Build as your normal user. This creates a `result` symlink and leaves the running system and boot menu alone. **Stop if the build fails.** An older `result` may still exist.

```bash
nixos-rebuild build --flake ".#$(hostname)"
```

Compare the successful build with the running system. Check the kernel, systemd, desktop and work tools for unexpected removals or downgrades. Press `q` to leave the pager.

```bash
nvd diff /run/current-system result | less -R
```

#### 3. Set the next boot and reboot

Keep a known-good generation until the new release is verified. Use `boot` so the kernel and system services start together. Both `switch` and `test` would activate changes in the current session.

```bash
sudo nixos-rebuild boot --flake ".#$(hostname)"
```

If that fails, resolve the error before rebooting. Once it succeeds, save your work and reboot.

```bash
systemctl reboot
```

#### 4. Verify after login

Confirm the target release and check for failed system and user services.

```bash
nixos-version
```

```bash
systemctl --failed
```

```bash
systemctl --user --failed
```

Check Wi-Fi, audio, suspend and your usual work tools. Open a fresh Bash shell to confirm the old release notice is gone.

#### Recovery

If the new generation fails to boot or log in, reboot and select the previous working generation. On `darterpro`, hold Space during startup to show systemd-boot. On the other hosts, use the NixOS generations submenu in GRUB.

Booting an older entry is a one-time choice. If the failed upgrade is still the latest system generation and the previous one is the working generation, restore that previous boot default from the repo root.

```bash
sudo nixos-rebuild boot --rollback --flake ".#$(hostname)"
```

A rollback leaves the checkout and application data unchanged. Fix the configuration or return to the known-good revision before the next rebuild.

## Updating local packages (`pkgs/`)

Packages defined in `pkgs/` are pinned to an upstream version with one or more content hashes. These hashes are **not** the same as anything GitHub displays — Nix unpacks the source and re-hashes it in NAR (Nix archive) format, so you can't just paste a release SHA from a GitHub release page.

Most packages have at least:

- A source `hash` inside `fetchFromGitHub` / `fetchurl` / etc. — hash of the unpacked source tree.
- A dependency-closure hash, named per ecosystem:
  - Go: `vendorHash` (vendored Go modules)
  - Rust: `cargoHash` / `cargoLock`
  - Node: `npmDepsHash`, `pnpmDeps.hash`, `yarnDeps.hash`
  - Python: varies by builder

The dependency-closure hash changes whenever the lockfile (`go.sum`, `Cargo.lock`, etc.) changes upstream, even across patch releases.

### Bumping a version

Two workflows, pick whichever:

**1. `nix-update` (easiest):** automates version bump + hash recompute.

```bash
nix-update --flake --version 0.2.2 agentpen
```

**2. Fake-hash dance (manual, always works):** edit the package file, bump `version`, replace each hash with `lib.fakeHash` (add `lib` to the function args if needed), then rebuild. Nix will fail with the actual hash in the error message — paste it back in. Repeat for each hash field.

```nix
src = fetchFromGitHub {
  # ...
  rev = "v${version}";
  hash = lib.fakeHash;   # rebuild, copy real hash from error, paste here
};

vendorHash = lib.fakeHash;  # same dance
```

Then rebuild as normal:

```bash
sudo nixos-rebuild switch --flake .#<host>
```

## Repo structure

```
nix-workstation/
├── flake.nix                          # Root flake (inputs + one mkHost per machine)
├── flake.lock                         # Pinned input versions
├── pkgs/                              # Locally packaged tools (agentpen, kots, …)
└── hosts/
    ├── common/
    │   ├── default.nix                # Shared desktop — every host imports this
    │   ├── release-notifier.nix       # Stable release check and Bash notice
    │   ├── vaults.nix                 # gocryptfs vaults (imported by default.nix)
    │   ├── homelab.nix                # Opt-in: WireGuard tunnel + NFS shares
    │   ├── gaming.nix                 # Opt-in: Steam, Prismlauncher
    │   ├── sdr.nix                    # Opt-in: rtl-sdr/hackrf + radio tooling
    │   ├── android.nix                # Opt-in: Android SDK, emulator, JDK
    │   ├── kinesis.nix                # Opt-in: Kinesis Freestyle Pro key remaps
    │   ├── step-agent.nix             # Opt-in: Smallstep device agent (vendored module)
    │   ├── smallstep-lab.nix          # Opt-in: local Smallstep lab (low ports, lab hostnames)
    │   └── smallstep-tools.nix        # Home Manager module: work tooling
    └── <host>/
        ├── default.nix                # Host entry point (hostname, HM imports)
        ├── configuration.nix          # Host system config + which common modules
        └── hardware-configuration.nix # Hardware-specific (generated, machine-specific)
```

Adding a host: create `hosts/<host>/` (the three files above), add a `mkHost`
entry in `flake.nix`, and add `.Xresources.<host>` + `.xsession.<host>` to the
dotfiles repo — Home Manager selects those by hostname and evaluation fails
without them.

## Notes

- The dotfiles flake input is `github:cwage/dotfiles`. Use `--override-input dotfiles path:...` (see "Dotfiles changes" above) to test local edits before pushing.
- Home Manager symlinks dotfiles into the Nix store, so dotfile edits require a rebuild to take effect.
- `hardware-configuration.nix` is machine-specific and generated by `nixos-generate-config`.
