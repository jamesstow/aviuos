# nix-config: Learning Guide

A week-by-week curriculum for evolving this repo while building a real
understanding of NixOS. Each week has three parts:

1. **The concept** — why NixOS works this way
2. **REPL exercises** — explore it interactively before touching any files
3. **The repo change** — apply what you learned to a real problem

You already know the Nix language. This fills in the NixOS-specific layer:
the module system, derivations, overrides, overlays, and flake patterns.

Skip ahead if something is already obvious. Come back if a later week references
something that doesn't click.

---

## How to use the REPL

The Nix REPL is your best friend. Start it from anywhere:

```sh
nix repl
```

Useful REPL commands:

```
:lf .                      # load the flake in the current directory
:lf installs/personal      # load a specific flake
:l <nixpkgs>               # load nixpkgs (gives you `pkgs`, `lib`)
:t expr                    # show the type of an expression
:p expr                    # pretty-print a value (recurse into attrs)
:q                         # quit
```

In this repo, the most useful thing is loading an install flake and then
walking the evaluated config tree:

```sh
cd installs/personal
nix repl
nix-repl> :lf .
nix-repl> nixosConfigurations.alara.config.boot.plymouth
```

This shows you the *fully evaluated* NixOS config — every option resolved,
every mkDefault and mkIf already applied. It's the ground truth for debugging.

---

## Week 1 — The Module System

**Goal:** Understand how NixOS turns a pile of `.nix` files into a single
merged config, and why some values win when they conflict.

### The concept

A NixOS module is just a function:

```nix
{ config, lib, pkgs, ... }:
{
  options.myThing.enable = lib.mkEnableOption "my thing";

  config = lib.mkIf config.myThing.enable {
    environment.systemPackages = [ pkgs.hello ];
  };
}
```

The module system collects every module's `options` declarations and merges
them into a single schema. Then it evaluates all the `config` blocks and merges
those too. The `config` block in your module can read from any option — not
just ones you declared — because everything is evaluated lazily and
simultaneously (no ordering needed).

**The merge priority ladder** (important — memorise this):

| Function | Priority | Meaning |
|---|---|---|
| `lib.mkForce` | 150 | Wins against everything |
| (plain value) | 100 | Normal |
| `lib.mkDefault` | 50 | Loses to any explicit value |
| `lib.mkOptionDefault` | 15 | Only for module internals |

When two modules set the same option, the higher priority wins. If they're the
same priority, NixOS errors (conflict) unless the type is a list or attrset,
which get merged automatically.

**`lib.mkIf`** is not a conditional — it produces a "conditional value" that
the module system resolves after everything is collected. This is why you can
write `lib.mkIf config.something.enable { ... }` even when `something` is
defined in a completely different module loaded after yours.

### REPL exercises

```sh
cd installs/personal && nix repl
nix-repl> :lf .

# See the fully-resolved Plymouth config
nix-repl> nixosConfigurations.alara.config.boot.plymouth

# Walk the option definition (description, type, default, etc.)
nix-repl> nixosConfigurations.alara.options.nixPlymouth.enable

# See what priority a value was set at
nix-repl> nixosConfigurations.alara.options.nixPlymouth.enable.highestPrio

# The aspects list on alara — see how it resolves
nix-repl> nixosConfigurations.alara.config.aspects

# See all packages on alara
nix-repl> nixosConfigurations.alara.config.environment.systemPackages
```

Now load nixpkgs directly to play with lib:

```sh
nix repl
nix-repl> :l <nixpkgs>

# Priority values
nix-repl> lib.mkDefault true        # { _type = "override"; priority = 50; content = true; }
nix-repl> lib.mkForce true          # { _type = "override"; priority = 150; content = true; }

# mkIf produces a conditional that the module system resolves
nix-repl> lib.mkIf true  { x = 1; }  # { x = 1; }
nix-repl> lib.mkIf false { x = 1; }  # { }

# Option types
nix-repl> lib.types.bool
nix-repl> lib.types.str
nix-repl> lib.types.listOf lib.types.str
nix-repl> lib.types.nullOr lib.types.path
```

### The repo change: fix the virtualisation namespace collision

Open `modules/system/virtualisation/default.nix`. It currently declares:

```nix
options.virtualisation.enable = lib.mkEnableOption "...";
```

NixOS already owns the `virtualisation.*` namespace (for VMs, containers, etc.).
Defining your own option under it causes a type conflict at evaluation.

**Fix:** rename the option to `podmanVirt` or just fold the `enable` guard into
the existing `podman` module. The right answer here is: this module enables
Podman + Podman Desktop, so it should live under a `podman`-adjacent namespace,
not `virtualisation`.

Check after fixing:
```sh
cd installs/personal && nix eval .#nixosConfigurations.alara.config.virtualisation --apply builtins.attrNames
# Should show NixOS's own virtualisation options, no conflict error
```

**What you learned:** NixOS module namespaces are global and shared with
upstream. Any option you define at `options.X.Y` must not collide with a path
NixOS already uses. Prefix your custom options or nest them under a unique
top-level name (the existing `nixPlymouth`, `autoUpdate`, `nixSettings` pattern
is correct).

---

## Week 2 — Flake Inputs and the Dependency Graph

**Goal:** Understand what a flake input actually is, how the lockfile works,
and how this repo's `mkOutputs` threads inputs through to every host.

### The concept

A flake input is a pinned, content-addressed source. When you write:

```nix
inputs.nixpkgs.url = "github:nixos/nixpkgs/nixos-26.05";
```

Nix fetches the repo, hashes it, and stores that hash in `flake.lock`. Future
builds use the hash, not the URL — so your system is reproducible even if the
branch moves.

**`follows`** prevents duplicate copies of the same input:

```nix
inputs.home-manager = {
  url = "github:nix-community/home-manager/release-26.05";
  inputs.nixpkgs.follows = "nixpkgs";  # use OUR nixpkgs, not home-manager's
};
```

Without `follows`, you'd have two different nixpkgs in the closure — two copies
of glibc, two GCCs, etc. With it, everyone uses the same one.

**`self`** is special — it refers to the current flake. You can use
`self.outPath` to get the store path of the flake's source tree, or
`self.nixosConfigurations` to reference your own outputs.

**How this repo threads inputs:** `lib/mkOutputs.nix` takes all base flake
inputs as its first argument and passes them to every module via `specialArgs`
and the `sharedModules` list. Downstream install flakes never need to redeclare
`nixpkgs`, `home-manager`, etc. — they inherit everything through `mkOutputs`.

**Sharing config between estates:** the repo root is the flake; everything
under `installs/` is a *usage* of it. So anything two estates need to share
belongs in the flake's own library (`modules/`, `lib/`, `themes/`), never in a
second top-level copy of an install-shaped directory. Per-person config (a
user's shell, dotfiles) is the exception: it isn't shared infrastructure, so
it lives in the private repo holding that person's estates, imported by path
from each estate's `users/<name>/default.nix`.

### REPL exercises

```sh
nix repl
nix-repl> :lf .         # load the BASE flake (nix-config root)

# See all inputs
nix-repl> inputs

# nixpkgs is an input — it's just a flake
nix-repl> inputs.nixpkgs.legacyPackages.x86_64-linux.hello.version

# The base flake exposes lib.mkOutputs
nix-repl> lib.mkOutputs
# (you'll see it's a function)

# Check the lockfile contents
nix-repl> builtins.fromJSON (builtins.readFile ./flake.lock)
```

### The repo changes

**1. Absolute path inputs — done**

Two absolute paths used to hardcode this machine's layout:

```nix
# flake.nix — a local checkout that only exists on one machine:
vui.url = "path:/home/jim/projects/personal/vui";

# installs/*/flake.nix — the base flake, by absolute path:
nix-base.url = "path:/home/jim/nix-config";
```

`vui` was unused (its only reference in `modules/system/vpn` was commented out),
so it is gone from `flake.nix`, from the `mkOutputs.nix` destructure, and from
`specialArgs`. If it ever comes back, publish it as `github:jimstow/vui` rather
than pointing at a checkout.

`nix-base` is now relative:

```nix
nix-base.url = "path:../..";
```

Nix 2.26+ resolves a relative path input against the *referring flake's* own
location, and when both live in one git tree it stays inside that tree — so
`installs/personal` finds the repo root no matter where the repo is cloned.
This is why the install flakes can be checked out to any directory now.

**2. Fix `friends/flake.nix`**

The current file calls `mkOutputs` with three arguments. `mkOutputs` takes one
attrset. It also references `pkgs` which isn't in scope. Fix:

```nix
{
  description = "Friends NixOS configuration";

  outputs = { nix-base, ... }:
    nix-base.lib.mkOutputs {
      hostsDir = ./hosts;
      usersDir = ./users;
    };

  inputs.nix-base.url = "path:../..";
}
```

**3. Add `nixos-hardware` to `specialArgs`**

`nixos-hardware` is already a flake input but is never used. Hosts need it
in scope to do things like:

```nix
# hosts/mypi/hardware-configuration.nix
{ nixos-hardware, ... }:
{
  imports = [ nixos-hardware.nixosModules.raspberry-pi-5 ];
}
```

In `lib/mkOutputs.nix`, add `nixos-hardware` to the pattern match at the top
and to `specialArgs`:

```nix
# lib/mkOutputs.nix line 1 — add nixos-hardware to the destructure
{ self, nixpkgs, home-manager, stylix, sops-nix, plasma-manager,
  disko, tsui, globalprotect-openconnect, nixos-wsl,
  nixos-hardware, ... }@inputs:

# specialArgs — add it here
specialArgs = { inherit tsui aviuosLib globalprotect-openconnect
                        plasma-manager nixos-wsl nixos-hardware; };
```

**What you learned:** Flake inputs are the dependency graph of your system.
`follows` keeps it acyclic and avoids duplication. The base flake is a
multiplier — one input change here propagates to every downstream host, which
is both powerful and a responsibility.

---

## Week 3 — Writing a Proper Hardware Module

**Goal:** Take the broken `hardware/pi5/default.nix` stub and rewrite it as a
real NixOS module. Understand the full module shape.

**Current state:** `modules/hardware/` is now loaded by `modules/default.nix`
(`loadModules ./hardware`), alongside `./system` and `./configurations`. That
meant the pi5 stub had to at least parse — it previously ended in `};` and was
a syntax error, so it has been given the `options`/`config` skeleton below and
gated behind `pi5.enable` (off by default).

What's still yours to do: the audio half. The old stub set `sound.enable` and
`hardware.pulseaudio.enable`, both removed from nixpkgs; the replacement is
`services.pipewire` plus the `dtparam=audio=on` firmware config. There's a
`TODO` marking the spot.

Note the namespace: this repo puts aspect options at the top level (`pi5`,
`laptop`, `framework`), not under `hardware.*`, so that `modules/aspects.nix`
can switch them on by name. The examples below use `hardware.pi5` to show the
general shape — the real module uses `config.pi5`.

Worked examples of the same skeleton now live in
`modules/hardware/graphics/{amd,nvidia}` — the NVIDIA one also shows
`assertions`, and the pair shows how to write two modules that can both be
enabled on one machine.

### The concept

Every NixOS module follows the same skeleton:

```nix
{ config, lib, pkgs, ... }:

let
  cfg = config.hardware.pi5;   # shorthand — avoids repeating the path
in
{
  options.hardware.pi5 = {
    enable = lib.mkEnableOption "Raspberry Pi 5 hardware support";

    # Additional options go here. Each needs a type, default, and description.
    gpu.memory = lib.mkOption {
      type        = lib.types.ints.between 16 512;
      default     = 128;
      description = "GPU memory split in MB.";
    };
  };

  config = lib.mkIf cfg.enable {
    # Everything here only applies when cfg.enable is true
    boot.loader.grub.enable = false;
    # etc.
  };
}
```

The `let cfg = config.hardware.pi5; in` idiom is universal in NixOS modules.
It's just a convenience — `cfg.enable` is shorter than
`config.hardware.pi5.enable` and the intent is clearer.

**Why `lib.mkIf` in `config`, not `if ... then ... else {}`?**

Because `if` evaluates eagerly. `lib.mkIf` produces a deferred conditional that
the module system handles. Using plain `if` can cause infinite recursion when an
option's value depends (transitively) on another option in the same attrset.
Always use `lib.mkIf` in module `config` blocks.

### REPL exercises

```sh
nix repl
nix-repl> :l <nixpkgs>

# Explore the types available for mkOption
nix-repl> lib.types.bool
nix-repl> lib.types.int
nix-repl> lib.types.ints.between 0 100
nix-repl> lib.types.enum [ "grub" "systemd-boot" "none" ]
nix-repl> lib.types.listOf lib.types.str
nix-repl> lib.types.attrsOf lib.types.str

# mkEnableOption is just mkOption with a specific type/default/description
nix-repl> lib.mkEnableOption "my feature"
# Returns: { _type = "option"; default = false; description = "Whether to enable my feature."; type = ...; }

# See how mkIf interacts with the merge
nix-repl> lib.mkMerge [ { a = 1; } (lib.mkIf false { b = 2; }) ]
# Result: { a = 1; }  (the false branch disappears)
nix-repl> lib.mkMerge [ { a = 1; } (lib.mkIf true { b = 2; }) ]
# Result: { a = 1; b = 2; }
```

### The repo change: fix `hardware/pi5/default.nix`

The current file unconditionally sets things and uses a deprecated loader
option. Replace it with a proper module.

The correct modern approach for Pi 5 on NixOS 25.05+ is:
- Use `nixos-hardware.nixosModules.raspberry-pi-5` for the hardware baseline
- Use the generic `boot.loader.generic-extlinux-compatible` or systemd-boot
- PipeWire, not PulseAudio (the existing `audio` module handles this)

```nix
# modules/hardware/pi5/default.nix
{ config, lib, pkgs, nixos-hardware, ... }:

let
  cfg = config.hardware.pi5;
in
{
  options.hardware.pi5 = {
    enable = lib.mkEnableOption "Raspberry Pi 5 hardware support";
  };

  config = lib.mkIf cfg.enable {
    imports = [ nixos-hardware.nixosModules.raspberry-pi-5 ];

    # Pi 5 uses a VC4 GPU — no discrete GPU
    hardware.opengl.enable = true;

    # Ethernet + WiFi on the Pi 5
    networking.useDHCP = lib.mkDefault true;
  };
}
```

Then wire `hardware/` into `modules/default.nix` so it's auto-discovered:

```nix
# modules/default.nix
{ ... }@inputs:
let
  loadModules = import ../lib/loadModules.nix inputs;
in
{
  imports =
    (loadModules ./system)
    ++ (loadModules ./configurations)
    ++ (loadModules ./hardware);   # add this line
}
```

Now `rogal/configuration.nix` with `hardware.pi5.enable = true` will actually
evaluate correctly.

**What you learned:** The `let cfg = ...; in { options = ...; config = mkIf cfg.enable ...; }`
skeleton is the universal NixOS module shape. The `options` block is the
contract; the `config` block is the implementation. Keeping them separate and
gated on `enable` means modules compose without stomping on each other.

---

## Week 4 — Profiles and the Configuration Namespace

**Goal:** Fix `configurations.default` being too opinionated, add machine-class
profiles, and understand how to structure configs for a multi-purpose fleet.

### The concept

`configurations.default` currently auto-enables itself with
`lib.mkEnableOption "..." // { default = true; }` — meaning every host
gets Bluetooth, k3s, tailscale, devops tools, GoLand, and WhatsApp unless
it explicitly opts out. A Raspberry Pi, a homelab server, and a friend's
gaming rig all inherit this.

The right structure is an inverted pyramid:

```
configurations.minimal     — literally nothing extra (for servers, Pis, CI)
configurations.default     — shared baseline only (locale, nix settings)
configurations.desktop     — display server, audio, Bluetooth
configurations.developer   — dev tools, k3s, devops
configurations.personal    — Jim-specific apps (Krita, KDE, gaming)
configurations.gaming      — Steam, Lutris, GPU drivers
configurations.homelab     — services, monitoring, storage
```

Each builds on the one below. A gaming rig enables `gaming` + `desktop`. A
Pi enables `minimal`. A work laptop enables `developer` + `desktop`. You
choose the floor for each machine, rather than opting out of a kitchen-sink
default.

**`lib.mkMerge`** is useful here — it lets you compose multiple config blocks
cleanly within a single module:

```nix
config = lib.mkMerge [
  (lib.mkIf cfg.desktop.enable { /* desktop config */ })
  (lib.mkIf cfg.developer.enable { /* developer config */ })
];
```

### REPL exercises

```sh
cd installs/personal && nix repl
nix-repl> :lf .

# See what configurations.default currently enables for alara
nix-repl> nixosConfigurations.alara.config.configurations

# See what aspects are active
nix-repl> nixosConfigurations.alara.config.aspects

# See the full package list (this will be long)
nix-repl> map (p: p.name) nixosConfigurations.alara.config.environment.systemPackages
```

```sh
nix repl
nix-repl> :l <nixpkgs>

# lib.mkMerge combines multiple attrsets
nix-repl> lib.mkMerge [ { a = 1; } { b = 2; } ]   # { a = 1; b = 2; }

# It handles nested conflicts correctly
nix-repl> lib.mkMerge [ { x.a = 1; } { x.b = 2; } ]  # { x = { a = 1; b = 2; }; }
```

### The repo change: pare back `configurations.default`

Move everything opinionated out of `configurations/default/default.nix` into
`configurations/developer/default.nix`. The new default should be a thin
baseline any machine can have without surprises.

`configurations/default/default.nix` — keep only:
```nix
# Genuinely universal: locale, nix settings, auto-update wiring
# Nothing that a Pi or a server would find strange
```

`configurations/developer/default.nix` — new file with the dev-specific stuff
currently in default (k3s, tailscale, devops, ai, securityTools, etc.).

Update `installs/personal/base.nix` and `installs/work/base.nix` to enable
`configurations.developer.enable = true` in addition to (or instead of) the
default aspects.

**What you learned:** The `configurations.*` layer is where fleet-wide defaults
live. The rule: if a machine type in your fleet would find a default surprising,
it belongs one level higher. Defaults should be boring.

---

## Week 5 — Derivations

**Goal:** Understand what a derivation actually is, how `pkgs.hello` relates to
`/nix/store/...`, and why this matters when you want to write a custom package.

### The concept

In Nix, a **derivation** is a build recipe stored in the Nix store as a `.drv`
file. It describes:
- The builder (usually bash or `stdenv`)
- The inputs (other store paths)
- The outputs (usually a single directory)
- Environment variables passed to the builder

When you evaluate `pkgs.hello`, Nix doesn't build anything — it just produces
a derivation description. Building happens when you force evaluation of the
store path (e.g. `nix build`, or NixOS system activation).

The store path structure:
```
/nix/store/<hash>-<name>-<version>/
```

The hash is deterministic: the same inputs always produce the same hash. If
two people build the same package with the same inputs, they get the same hash
and can share the binary cache.

**`stdenv.mkDerivation`** is the standard builder:

```nix
pkgs.stdenv.mkDerivation {
  pname   = "mypkg";
  version = "1.0";
  src     = ./src;                      # or pkgs.fetchFromGitHub { ... }
  buildInputs = [ pkgs.openssl ];       # runtime deps
  nativeBuildInputs = [ pkgs.cmake ];   # build-time only (cross-compile aware)
  # Default phases: unpackPhase, configurePhase, buildPhase, installPhase
  # Each can be overridden with installPhase = "..."; etc.
}
```

The difference between `buildInputs` and `nativeBuildInputs`:
- `buildInputs` — linked into the output, available at runtime
- `nativeBuildInputs` — only needed at build time, not in the closure

### REPL exercises

```sh
nix repl
nix-repl> :l <nixpkgs>

# A package is a derivation
nix-repl> pkgs.hello.type            # "derivation"
nix-repl> pkgs.hello.name            # "hello-2.12.1"
nix-repl> pkgs.hello.version         # "2.12.1"
nix-repl> pkgs.hello.drvPath         # /nix/store/...-hello-2.12.1.drv
nix-repl> pkgs.hello.outPath         # /nix/store/...-hello-2.12.1
nix-repl> "${pkgs.hello}"            # same as outPath (string coercion)

# Look inside the derivation
nix-repl> pkgs.hello.buildInputs
nix-repl> pkgs.hello.nativeBuildInputs
nix-repl> pkgs.hello.meta.license

# A package's source
nix-repl> pkgs.hello.src
nix-repl> pkgs.hello.src.url         # where it came from

# The full closure (everything needed to run hello)
nix-repl> pkgs.hello.buildInputs     # runtime deps
```

Try building something small:
```sh
nix build nixpkgs#hello
ls -la result/bin/hello
./result/bin/hello
```

### The repo change: write a custom package

If you have a local tool (a script, a small binary) that you want to package,
this is the week to do it. Create `packages/<name>/default.nix`:

```nix
{ stdenv, lib }:

stdenv.mkDerivation {
  pname   = "my-script";
  version = "1.0";
  src     = ./.;

  installPhase = ''
    mkdir -p $out/bin
    cp my-script.sh $out/bin/my-script
    chmod +x $out/bin/my-script
  '';

  meta = {
    description = "My custom script";
    license     = lib.licenses.mit;
  };
}
```

Then expose it from the flake:
```nix
# flake.nix outputs
packages.x86_64-linux.my-script = pkgs.callPackage ./packages/my-script { };
```

**What you learned:** Derivations are the atoms of Nix. Everything — packages,
system configs, even your NixOS system closure — is a derivation. The hash
in the store path is what makes Nix reproducible. You can always trace any
installed file back to the `.drv` that produced it.

---

## Week 6 — Overrides and Overlays

**Goal:** Understand how to change a package without forking nixpkgs, and when
overlays are the right tool versus one-off overrides.

### The concept

**`pkg.override { }`** — changes the arguments passed to the package function.
Every package in nixpkgs is called with its dependencies as arguments.
`override` lets you substitute different values:

```nix
# Enable a build flag that's off by default
pkgs.htop.override { withSensors = true; }

# Use a different version of a dependency
pkgs.myApp.override { openssl = pkgs.openssl_3; }
```

**`pkg.overrideAttrs (prev: { })`** — changes the `mkDerivation` call itself.
Use it when you need to change the source, version, build phases, or
environment variables:

```nix
pkgs.hello.overrideAttrs (prev: {
  version = "2.12.2";
  src = pkgs.fetchurl {
    url    = "mirror://gnu/hello/hello-2.12.2.tar.gz";
    sha256 = "sha256-...";
  };
})
```

**Overlays** apply overrides globally, across the entire `pkgs` attrset:

```nix
# An overlay is a function: final -> prev -> attrset
nixpkgs.overlays = [
  (final: prev: {
    hello = prev.hello.overrideAttrs (old: {
      version = "2.12.2";
      # ...
    });
  })
];
```

`final` is the result of all overlays applied (use for cross-references).
`prev` is pkgs before this overlay (use for the base package).

**When to use each:**
- One package in one place → `override` / `overrideAttrs` inline
- Same change needed everywhere → overlay in `nixpkgs.overlays`
- Completely new package → `pkgs.callPackage ./my-pkg { }` or a flake package output

### REPL exercises

```sh
nix repl
nix-repl> :l <nixpkgs>

# override changes function arguments
nix-repl> pkgs.hello.override { }    # no change — same result
# For packages with feature flags, you'd do:
# pkgs.vim.override { guiSupport = true; }

# overrideAttrs changes the derivation
nix-repl> (pkgs.hello.overrideAttrs (p: { pname = "custom-hello"; })).name
# "custom-hello-2.12.1"

# Overlays are just functions — you can apply one manually
nix-repl> let
    myOverlay = final: prev: { hello = prev.hello.overrideAttrs (_: { pname = "my-hello"; }); };
    pkgs2 = pkgs.extend myOverlay;
  in pkgs2.hello.name
# "my-hello-2.12.1"

# pkgs.extend lets you try overlays in the REPL without rebuilding nixpkgs
nix-repl> (pkgs.extend (f: p: { customPkg = p.hello; })).customPkg.name
```

### The repo change: gate Stylix and plasma-manager

Right now `stylix` and `plasma-manager` are loaded unconditionally for every
host — including Pis, servers, and WSL. They're harmless when not configured,
but they add to the module evaluation time and clutter the option tree.

Add a `desktop` option (or use the `theme` module's enable flag) and gate these
in `lib/mkOutputs.nix`:

```nix
# Instead of always including stylix unconditionally in sharedModules,
# wrap it in an inline module that only activates Stylix config when enabled.
# The import still needs to be there (for the options to exist),
# but stylix.nixosModules.stylix is designed to be no-op when not configured.
```

For now the practical fix is ensuring no Stylix options fire on non-desktop
hosts. Check a Pi/server config:

```sh
cd installs/personal && nix eval .#nixosConfigurations.rogal.config.stylix --apply builtins.attrNames
```

**What you learned:** `override` and `overrideAttrs` are surgical — they patch
one package in one place. Overlays are systemic — they patch the whole package
set. The NixOS `nixpkgs.overlays` option is where you put overlays that should
affect every package on the system.

---

## Week 7 — LSP, Tooling, and Self-Documenting Config

**Goal:** Get nixd autocompleting your custom options, and make the repo
navigable without having to read every file.

### The concept

`nixd` (the Nix language server) needs to know:
1. Where to find NixOS options (it evaluates your nixpkgs to get them)
2. Where to find your *custom* options (your modules)

Without configuration, nixd knows about upstream NixOS options but not your
`audio.enable`, `nixPlymouth.logo`, etc. It can't autocomplete them, can't
show their descriptions, and can't navigate to their definitions.

The fix is a `.nixd.json` at the repo root (or in each install dir):

```json
{
  "nixpkgs": {
    "expr": "import <nixpkgs> { }"
  },
  "options": {
    "nixos": {
      "expr": "(builtins.getFlake \"path:.\").nixosConfigurations.alara.options"
    }
  }
}
```

This tells nixd: evaluate `alara`'s full option tree (which includes all your
custom options) and use it for completions. Type `nixPly` and it offers
`nixPlymouth.enable`, `nixPlymouth.logo`, etc.

**The `aspects` tradeoff:** `aspects = ["audio"]` is ergonomic but opaque to
the LSP — it's just a list of strings. Writing `audio.enable = true` directly
gives you jump-to-definition and description hover. Worth knowing when you care
about discoverability vs convenience.

**Descriptions matter.** The `description` field on `lib.mkOption` is what
appears in the LSP hover popup and in `nixos-option`. If a module option has no
description, nixd shows nothing. Check for missing descriptions:

```sh
grep -rn "mkOption" modules/ | grep -v "description"
```

### The repo change: add `.nixd.json`

In the repo root:

```json
{
  "nixpkgs": {
    "expr": "import (builtins.getFlake \"path:.\").inputs.nixpkgs { }"
  },
  "options": {
    "nixos": {
      "expr": "(builtins.getFlake \"path:installs/personal\").nixosConfigurations.alara.options"
    }
  }
}
```

Each install flake can have its own `.nixd.json` pointing at its own host.

After adding this, restart your LSP and type `nixPly` in any host config file —
you should see completions with descriptions.

Also add `.nixd.json` files in `installs/personal/` and `installs/work/` for
those contexts.

**What you learned:** The LSP is a force multiplier for discoverability — it
converts good module descriptions into live documentation. Every module you
write with `description = "..."` on each option becomes navigable code.

---

## Week 8 — Multi-User and Multi-Flake Patterns

**Goal:** Make `mkOutputs` a better base for friends' flakes, understand
`lib.mkMerge` / `lib.mkBefore` / `lib.mkAfter`, and add `extraModules`.

### The concept

**Module ordering with `lib.mkBefore` / `lib.mkAfter`:**

When a NixOS option is a list (e.g. `imports`, `environment.systemPackages`),
multiple modules contribute to it and the values are merged. Usually order
doesn't matter. When it does, use:

```nix
boot.initrd.availableKernelModules = lib.mkBefore [ "virtio_blk" ];
# Ensures this appears before other contributions to the list
```

The priority system (mkDefault/mkForce) applies to scalar values. List merging
uses `mkBefore`/`mkAfter` to control ordering within the merged list.

**`lib.mkMerge`** explicitly composes multiple config attrsets in one module:

```nix
config = lib.mkMerge [
  { environment.systemPackages = [ pkgs.git ]; }
  (lib.mkIf cfg.gui.enable { environment.systemPackages = [ pkgs.gitk ]; })
  (lib.mkIf cfg.delta.enable { programs.git.config.core.pager = "delta"; })
];
```

This is cleaner than deeply nested `if`s and keeps related config blocks
visually grouped.

**`extraModules` for downstream flakes:**

Right now a downstream flake can inject one `baseModule`. If they want two
shared modules (e.g. one for company branding, one for security policy), they
must manually merge them. Adding `extraModules ? []` to `mkOutputsWith` is a
small API improvement with large ergonomic payoff.

### REPL exercises

```sh
nix repl
nix-repl> :l <nixpkgs>

# mkBefore/mkAfter are list-ordering helpers
nix-repl> lib.mkBefore [ "a" "b" ]
# { _type = "order"; priority = 500; content = ["a" "b"]; }

nix-repl> lib.mkAfter [ "z" ]
# { _type = "order"; priority = 1500; content = ["z"]; }

# mkMerge combines config blocks
nix-repl> lib.mkMerge [ { a = 1; } { b = 2; } { c = lib.mkIf false 3; } ]
# { a = 1; b = 2; }
```

### The repo changes

**1. Add `extraModules` to `mkOutputsWith`**

```nix
# lib/mkOutputs.nix
{ hostsDir      ? null
, wslHostsDir   ? null
, usersDir      ? null
, homeUsersDir  ? null
, baseModule    ? null
, extraModules  ? []         # new
, plymouthLogo  ? ../assets/aviuos.png
}:
...
sharedModules =
  [ ../modules
    ../configuration.nix
    { nixPlymouth.logo = plymouthLogo; }
    home-manager.nixosModules.home-manager
    stylix.nixosModules.stylix
    sops-nix.nixosModules.sops
    disko.nixosModules.disko
  ]
  ++ extraModules                          # new
  ++ lib.optional (baseModule != null) baseModule
  ++ userSysModules
  ++ lib.optional (knownUsers != []) hmModule;
```

A friend's flake can now do:

```nix
nix-base.lib.mkOutputs {
  hostsDir     = ./hosts;
  usersDir     = ./users;
  extraModules = [ ./shared/common.nix ./shared/security.nix ];
};
```

**2. Add a `configurations/homelab/default.nix` profile**

A minimal template for future homelab hosts:

```nix
{ config, lib, pkgs, ... }:

let cfg = config.configurations.homelab; in
{
  options.configurations.homelab.enable =
    lib.mkEnableOption "homelab server profile";

  config = lib.mkIf cfg.enable {
    # Server-appropriate defaults
    services.openssh = {
      enable          = true;
      settings.PasswordAuthentication = false;
    };
    networking.firewall.enable = true;

    # No desktop, no Bluetooth
    configurations.default.enable = lib.mkDefault true;
  };
}
```

**What you learned:** `mkBefore`/`mkAfter` give you ordering within merged
lists. `lib.mkMerge` keeps complex modules readable. `extraModules` is a small
API change that makes the base flake genuinely multi-tenant without forcing
every downstream to route through a single `baseModule` file.

---

---

## Project A — Raspberry Pi 5 (PiKaraoke)

This project ties together Weeks 2, 3, and 5. You'll fix the Pi hardware module,
wire in `nixos-hardware`, get audio working properly, and package (or wrap)
PiKaraoke as a NixOS service.

The host is `rogal`. Its current `configuration.nix` sets
`hardware.pi5.enable = true` and `configurations.default.enable = false` — the
right idea, but the `hardware.pi5` module it references is broken. You'll fix
that first.

### Step 1 — Fix the hardware module (Week 3 prerequisite)

You did this in Week 3, but here's what it needs to do specifically for a
PiKaraoke machine:

```nix
# modules/hardware/pi5/default.nix
{ config, lib, nixos-hardware, ... }:

let cfg = config.hardware.pi5; in
{
  options.hardware.pi5 = {
    enable = lib.mkEnableOption "Raspberry Pi 5 hardware support";
  };

  config = lib.mkIf cfg.enable {
    imports = [ nixos-hardware.nixosModules.raspberry-pi-5 ];

    # The Pi 5 uses a dedicated HDMI audio device — tell ALSA which card is default
    # PiKaraoke needs audio output on the HDMI or 3.5mm jack
    boot.kernelParams = [ "snd_bcm2835.enable_hdmi=1" "snd_bcm2835.enable_headphones=1" ];

    # Use PipeWire — not PulseAudio (which the old module incorrectly set)
    # The `audio` module in this repo handles PipeWire — just enable it.
    # Do NOT set hardware.pulseaudio.enable here; it conflicts with PipeWire.

    networking.useDHCP = lib.mkDefault true;
  };
}
```

The old module set `hardware.pulseaudio.enable = true` and
`boot.loader.raspberryPi.firmwareConfig`. Both are wrong:
- PulseAudio conflicts with the PipeWire setup in the `audio` module
- `boot.loader.raspberryPi` doesn't exist in NixOS 25.05+ (Pi support moved to `nixos-hardware`)

### Step 2 — Update rogal's configuration

```nix
# installs/personal/hosts/rogal/configuration.nix
{ ... }:
{
  networking.hostName = "rogal";
  allowedUsers = [ "jim" ];

  sops.age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
  sops.defaultSopsFile = ../../users/jim/syncthing.yaml;
  sops.secrets."syncthing_cert" = { owner = "jim"; };
  sops.secrets."syncthing_key"  = { owner = "jim"; };

  configurations.default.enable = false;
  hardware.pi5.enable           = true;

  # PiKaraoke needs audio and a display — enable these aspects
  audio.enable         = true;
  nixPlymouth.enable   = false;   # no framebuffer during boot on Pi via serial

  autoUpdate.branch = "users";
}
```

### Step 3 — What is PiKaraoke, and how does NixOS run services?

PiKaraoke is a Flask web app (Python) that:
1. Serves a browser UI on port 5555
2. Uses `yt-dlp` to download songs from YouTube
3. Uses `VLC` or `omxplayer` for playback
4. Needs `ffmpeg` for audio processing

In NixOS, long-running applications run as **systemd services** defined via
`systemd.services.<name>`. This is how you'd run any server process:

```nix
systemd.services.pikaraoke = {
  description   = "PiKaraoke";
  wantedBy      = [ "multi-user.target" ];
  after         = [ "network-online.target" "sound.target" ];

  serviceConfig = {
    Type       = "simple";
    ExecStart  = "${pkgs.pikaraoke}/bin/pikaraoke --port 5555 --download-path /var/lib/pikaraoke";
    Restart    = "on-failure";
    User       = "pikaraoke";
    WorkingDir = "/var/lib/pikaraoke";
    # These ensure the service can access the audio device
    SupplementaryGroups = [ "audio" ];
  };
};
```

### Step 4 — Package PiKaraoke (Week 5 applied)

PiKaraoke is not in nixpkgs. You have two options:

**Option A: Simple wrapper script** (easiest, Week 5 level):

```nix
# packages/pikaraoke/default.nix
{ python3Packages, yt-dlp, ffmpeg, vlc, lib }:

let
  pythonEnv = python3Packages.python.withPackages (ps: with ps; [
    flask
    flask-socketio
    requests
    configparser
    # check PiKaraoke's requirements.txt for the full list
  ]);
in
python3Packages.buildPythonApplication {
  pname   = "pikaraoke";
  version = "unstable-2024-01";

  src = python3Packages.fetchPypi {
    # Or use fetchFromGitHub if not on PyPI:
    # src = pkgs.fetchFromGitHub {
    #   owner = "vicwomg";
    #   repo  = "pikaraoke";
    #   rev   = "main";
    #   hash  = "sha256-...";  # get with: nix-prefetch-github vicwomg pikaraoke
    # };
    pname = "pikaraoke";
    version = "...";
    hash = "sha256-...";
  };

  propagatedBuildInputs = with python3Packages; [
    flask flask-socketio requests
  ];

  # yt-dlp and ffmpeg need to be on PATH at runtime
  makeWrapperArgs = [ "--prefix PATH : ${lib.makeBinPath [ yt-dlp ffmpeg vlc ]}" ];
}
```

**Option B: Use `pkgs.callPackage` with a `fetchFromGitHub` source**

To get the hash for `fetchFromGitHub`:
```sh
nix-shell -p nix-prefetch-github --run 'nix-prefetch-github vicwomg pikaraoke'
```
This outputs the `hash` you need. Every time you update the source, re-run this.

### Step 5 — Wire it into rogal's config as a NixOS module

Create `modules/services/pikaraoke/default.nix`:

```nix
{ config, lib, pkgs, ... }:

let cfg = config.services.pikaraoke; in
{
  options.services.pikaraoke = {
    enable = lib.mkEnableOption "PiKaraoke karaoke server";

    port = lib.mkOption {
      type    = lib.types.port;
      default = 5555;
      description = "Port for the PiKaraoke web interface.";
    };

    downloadPath = lib.mkOption {
      type    = lib.types.path;
      default = "/var/lib/pikaraoke";
      description = "Directory where downloaded songs are stored.";
    };
  };

  config = lib.mkIf cfg.enable {
    users.users.pikaraoke = {
      isSystemUser   = true;
      group          = "pikaraoke";
      extraGroups    = [ "audio" ];
      home           = cfg.downloadPath;
      createHome     = true;
    };
    users.groups.pikaraoke = { };

    systemd.services.pikaraoke = {
      description = "PiKaraoke";
      wantedBy    = [ "multi-user.target" ];
      after       = [ "network-online.target" "sound.target" ];
      serviceConfig = {
        Type             = "simple";
        ExecStart        = "${pkgs.pikaraoke}/bin/pikaraoke --port ${toString cfg.port} --download-path ${cfg.downloadPath}";
        Restart          = "on-failure";
        User             = "pikaraoke";
        Group            = "pikaraoke";
        WorkingDirectory = cfg.downloadPath;
      };
    };

    networking.firewall.allowedTCPPorts = [ cfg.port ];
  };
}
```

Notice the pattern: `isSystemUser = true` for services (no login shell, not in
`/home`), a matching group, and `extraGroups = ["audio"]` so it can reach the
sound device. This is the standard NixOS service user pattern.

Then in rogal:
```nix
services.pikaraoke.enable = true;
# optionally:
# services.pikaraoke.port = 5555;
```

### What you practised

- Fixing a broken hardware module and understanding why `nixos-hardware` exists
- The `systemd.services` pattern (how any server runs on NixOS)
- `isSystemUser` and the service user pattern
- `fetchFromGitHub` and why hashes are needed (`nix-prefetch-github`)
- `makeWrapperArgs` for adding tools to a Python app's PATH at runtime
- `networking.firewall.allowedTCPPorts` (firewall is on by default on NixOS)

---

## Project B — Laptop (Framework, dev work)

This project ties together Weeks 4, 6, and 7. You'll configure a Framework
laptop for daily development: hardware quirks, power management, and a clean
developer profile that doesn't auto-install things you don't want.

There's already a `laptop` module in `modules/system/laptop/default.nix` and a
`nixos-hardware` input. This project wires them together properly and adds a
new host.

### Step 1 — Create the host

Assume the laptop hostname is `caladrius` (you can rename). You'll generate
hardware config on first boot, but structure the files now:

```
installs/personal/hosts/caladrius/
  configuration.nix
  hardware-configuration.nix   ← generated on the machine with nixos-generate-config
```

```nix
# installs/personal/hosts/caladrius/configuration.nix
{ nixos-hardware, ... }:
{
  networking.hostName = "caladrius";
  allowedUsers = [ "jim" ];

  sops.age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];

  # nixos-hardware knows the correct kernel params, firmware, and quirks
  # for Framework 13 AMD (adjust to your model):
  imports = [ nixos-hardware.nixosModules.framework-13-7040-amd ];

  laptop.enable           = true;
  laptop.powerProfiles    = true;
  configurations.developer.enable = true;  # the profile you build in Week 4

  audio.enable            = true;
  bluetooth.enable        = true;

  autoUpdate.branch       = "users";
}
```

Notice the `imports` directly in the host config. `nixos-hardware` modules are
designed to be imported like this — they set `hardware.*` and `boot.*` options
appropriate to the exact device. You can layer them:

```nix
imports = [
  nixos-hardware.nixosModules.framework-13-7040-amd  # hardware baseline
  # add more if needed, e.g.:
  # nixos-hardware.nixosModules.common-pc-laptop-ssd
];
```

### Step 2 — Understand what nixos-hardware actually does

Before using a `nixos-hardware` module, read it:

```sh
# Find where nixos-hardware is fetched:
nix flake metadata installs/personal --json | jq '.locks.nodes["nixos-hardware"].locked'

# Browse the module source:
nix repl
nix-repl> :lf installs/personal
nix-repl> inputs.nixos-hardware.nixosModules
# tab-complete to see all available modules
```

Each `nixos-hardware` module is just a NixOS module like yours — it sets
kernel params, enables firmware, configures touchpad sensitivity, etc. Reading
the source teaches you what low-level options exist. For example, the Framework
module enables `hardware.framework.laptop16.audioFix` — you'd never know that
option existed without nixos-hardware surfacing it.

### Step 3 — Improve the laptop module

The current `modules/system/laptop/default.nix` is thin. Expand it with
options that are relevant to any laptop (not just Framework-specific — those
belong in the host config via nixos-hardware):

```nix
{ config, lib, pkgs, ... }:

let cfg = config.laptop; in
{
  options.laptop = {
    enable = lib.mkEnableOption "laptop hardware support";

    powerProfiles = lib.mkOption {
      type        = lib.types.bool;
      default     = true;
      description = "Enable power-profiles-daemon for CPU power management.";
    };

    autoSuspend = lib.mkOption {
      type        = lib.types.bool;
      default     = true;
      description = "Suspend on lid close and after idle timeout.";
    };

    # Framework-specific — only applies if hardware.inputmodule exists
    framework = lib.mkOption {
      type        = lib.types.bool;
      default     = false;
      description = "Enable Framework laptop extras (inputmodule, framework-tool).";
    };
  };

  config = lib.mkIf cfg.enable (lib.mkMerge [
    {
      services.power-profiles-daemon.enable = cfg.powerProfiles;

      # Laptop-universal: close lid → suspend
      services.logind.lidSwitch = lib.mkDefault "suspend";
    }

    (lib.mkIf cfg.autoSuspend {
      services.logind.extraConfig = ''
        IdleAction=suspend
        IdleActionSec=20min
      '';
    })

    (lib.mkIf cfg.framework {
      hardware.inputmodule.enable = true;
      environment.systemPackages  = [ pkgs.framework-tool ];
    })
  ]);
}
```

Notice `lib.mkMerge` with a list — this is cleaner than nested `lib.mkIf`
chains when you have several independent conditional blocks.

### Step 4 — Power management and the tradeoff between `mkDefault` and explicit values

`nixos-hardware` modules use `lib.mkDefault` for most settings. Your host
config uses plain values (priority 100). That means your host always wins
without needing `lib.mkForce`.

This is intentional — `nixos-hardware` sets sensible defaults, your host
overrides what you need to change.

```sh
# See this in action in the REPL:
cd installs/personal && nix repl
nix-repl> :lf .

# Find all options where priority is 50 (mkDefault) vs 100 (explicit)
# (shorthand: look at the option's highestPrio)
nix-repl> nixosConfigurations.caladrius.options.services.power-profiles-daemon.enable.highestPrio
```

### Step 5 — HiDPI / display scaling

Framework laptops have a 2256×1504 display that benefits from fractional
scaling. In NixOS + KDE (which the `theme` module enables), this is:

```nix
# In the host config or the laptop module under cfg.framework:
services.xserver.dpi = 200;  # or let KDE auto-detect

# For Wayland (which KDE Plasma 6 uses by default):
# Scaling is configured through KDE settings, not NixOS options directly.
# The nixos-hardware framework module already handles the correct DRM/KMS setup.
```

The broader lesson: not everything needs a NixOS option. Display scaling in
KDE Plasma 6 on Wayland is managed by the compositor at runtime via KDE
settings (which Plasma Manager can configure via home-manager — see
`programs.plasma.*` in your user's home-manager config).

### Step 6 — Developer profile (Week 4 applied)

Once you've done Week 4 and created `configurations/developer/default.nix`,
a development laptop just enables it:

```nix
configurations.developer.enable = true;
```

That profile should include your dev tools (k3s, devops, engineering, ai,
securityTools) without anything desktop/GUI specific. The desktop layer comes
from `audio.enable`, `bluetooth.enable`, and `theme.enable` — set
separately so a headless dev server can also use the developer profile.

### What you practised

- Using `nixos-hardware` as a layered import in a host config
- `lib.mkMerge` with a list for cleaner multi-conditional modules
- Why `mkDefault` in `nixos-hardware` means your host always wins
- The split between NixOS options (system config) and runtime KDE settings
  (home-manager / Plasma Manager)
- Creating a new host from scratch and generating hardware config on the machine

---

## Reference: NixOS Patterns Cheat Sheet

### Module skeleton

```nix
{ config, lib, pkgs, ... }:
let cfg = config.my.option; in
{
  options.my.option = {
    enable  = lib.mkEnableOption "description";
    setting = lib.mkOption {
      type        = lib.types.str;
      default     = "default-value";
      description = "What this does.";
      example     = "example-value";
    };
  };
  config = lib.mkIf cfg.enable { /* ... */ };
}
```

### Priority cheat sheet

```nix
lib.mkForce value          # priority 150 — wins against everything
value                      # priority 100 — normal
lib.mkDefault value        # priority 50  — loses to any explicit value
```

### Type reference

```nix
lib.types.bool
lib.types.int
lib.types.float
lib.types.str
lib.types.path
lib.types.package
lib.types.enum [ "a" "b" "c" ]
lib.types.listOf lib.types.str
lib.types.attrsOf lib.types.str
lib.types.nullOr lib.types.str
lib.types.either lib.types.int lib.types.str
lib.types.submodule { options = { ... }; }
```

### Flake patterns

```nix
# Propagate an input's nixpkgs to avoid duplication
inputs.foo.inputs.nixpkgs.follows = "nixpkgs";

# Load current flake in REPL
# nix-repl> :lf .

# Build a specific host
nixos-rebuild switch --flake .#hostname

# Check what a derivation evaluates to without building
nix eval .#nixosConfigurations.alara.config.boot.plymouth
```

### Common REPL patterns

```
# Walk an evaluated NixOS config
:lf installs/personal
nixosConfigurations.alara.config.<option-path>

# Check option metadata
nixosConfigurations.alara.options.<option-path>.description
nixosConfigurations.alara.options.<option-path>.default
nixosConfigurations.alara.options.<option-path>.type.name

# Explore a derivation
:l <nixpkgs>
pkgs.hello.drvPath
pkgs.hello.outPath
pkgs.hello.meta

# Try an overlay without rebuilding
pkgs.extend (final: prev: { hello = prev.hello.overrideAttrs (_: { pname = "test"; }); })
```

### Debugging

```sh
# Evaluate without building (fast — catches most errors)
nix eval .#nixosConfigurations.alara.config.system.build.toplevel

# Build and show what changed
nixos-rebuild build --flake .#alara
nvd diff /run/current-system result

# Trace why an option has its value
nix-repl> nixosConfigurations.alara.options.boot.plymouth.enable.files
# shows every module that touched this option

# Check which modules are loaded
nix-repl> nixosConfigurations.alara.config._module.args
```
