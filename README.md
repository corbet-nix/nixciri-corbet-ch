# nixciri

Declarative packaging and desktop integration for Ciri, a Niri-derived Wayland compositor.

`nixciri` is the public integration layer of the Ciri stack. It packages the pinned Ciri
runtime, wires it into NixOS and Arch/system-manager systems, and generates
`~/.config/ciri/config.kdl` from structured Home Manager options. It also translates the
neutral contracts published by the sibling `nixdesktop`, `nixdisplay`, and `nixgpu` modules
into Ciri's KDL grammar. Personal desktop policy — bindings, colours, gaps, rules, bar,
launcher, OSD, locker, polkit agent — is deliberately not shipped here.

## Position in the family

The compositor stack has three layers:

| Layer | Owner | Contains |
|---|---|---|
| Runtime | `ciri` | compositor source, renderer and protocol fixes, CLI and runtime identity |
| Public integration | `nixciri` | pinned package, platform wiring, config serialization and neutral-contract translation |
| Private values | host configuration | selected layout, bindings, colours, gaps, rules and host overrides |

Flake inputs from the family:

| Input | Used for |
|---|---|
| `ciri` | the compositor source and package that is wrapped and exported |
| `nixhost` (repository `nixhost-corbet-ch`) | `lib.probeFact` and `lib.collectProbes`, the defensive-read mechanism used for the `nixdisplay`, `nixdesktop`, and `nixgpu` probes |

No sibling `nix*` repository lists `nixciri` as a flake input. `nixdesktop`, `nixdisplay`,
`nixarch`, and `nixgpu` are not flake inputs either: this repository reads their options and
writes their options at module evaluation time only.

## Flake outputs

| Output | Contents |
|---|---|
| `packages.<system>.ciri`, `packages.<system>.default` | the pinned `ciri` package with a Mesa/EGL wrapper on the `ciri` executable |
| `nixosModules.ciri`, `nixosModules.default` | NixOS module, namespace `programs.ciri.*` |
| `systemManagerModules.ciri`, `systemManagerModules.default` | system-manager module, namespace `nixciri.*` |
| `homeManagerModules.ciri`, `homeManagerModules.default` | Home Manager module, namespace `programs.ciri.*` |
| `checks.<system>.*` | verification derivations, listed under [Checks and tests](#checks-and-tests) |
| `formatter.<system>` | `nixfmt-rfc-style` |

`<system>` is `x86_64-linux` or `aarch64-linux` for packages, modules, and formatter.

The package is the upstream `ciri` derivation with `makeWrapper` applied to `bin/ciri`. The
wrapper sets the defaults `__EGL_VENDOR_LIBRARY_FILENAMES` and `LIBGL_DRIVERS_PATH` to the
Mesa files shipped by `nixpkgs`, and exposes those paths as `passthru.nixciriMesaEnvironment`.
The IPC client is not wrapped and no renderer is forced.

## Home Manager module: `programs.ciri`

| Option | Type | Default | Purpose |
|---|---|---|---|
| `programs.ciri.enable` | boolean | `false` | Write `~/.config/ciri/config.kdl` |
| `programs.ciri.workspaces` | list of attribute sets | `[ ]` | Persistent named workspaces in declaration order |
| `programs.ciri.outputs` | attribute set of output entries | `{ }` | Manual, per-output KDL blocks keyed by connector name or identity string |
| `programs.ciri.layout` | null or string | `null` | Name of a `nixdisplay.layouts` entry to translate into output blocks |
| `programs.ciri.session` | null or string | `null` | Name of a `nixdesktop.sessions` entry whose device sets become `debug` lines |
| `programs.ciri.package` | null or package | `null` | Real Ciri package whose `.version` is asserted when `session` is set |
| `programs.ciri.extraOutputs` | lines | `""` | Raw KDL appended after the generated output blocks |
| `programs.ciri.binds` | attribute set of string, bind entry, or `null` | `{ }` | Keybindings keyed by key-combo string; `null` removes a merged key |
| `programs.ciri.extraStartup` | list of strings | `[ ]` | Raw startup lines appended after the translated contract |
| `programs.ciri.extraWindowRules` | lines | `""` | Raw `window-rule {}` blocks |
| `programs.ciri.extraBinds` | lines | `""` | Raw bind lines appended inside the generated `binds {}` block |
| `programs.ciri.extraTopLevel` | lines | `""` | Raw top-level KDL blocks appended at the end of the file |

The module writes one file and installs no package. When the `nixdesktop` session module is
present, it also sets `nixdesktop.session.readinessBridge` to `enable = true`,
`serviceName = "ciri"`, and `socketEnvironment = "NIRI_SOCKET"` with `mkDefault` priorities.

### `programs.ciri.workspaces.*`

| Option | Type | Default | Purpose |
|---|---|---|---|
| `name` | non-empty string | required | Persistent workspace name; numeric names are names, not indices |
| `openOnOutput` | null or string | `null` | Preferred output connector or identity; `null` leaves placement to Ciri |

Names must be unique case-insensitively; a duplicate fails evaluation.

### `programs.ciri.outputs.<name>`

The attribute name is quoted verbatim and used as the match string, so it may be a connector
name such as `eDP-1` or an identity string such as `Example Inc. EX-1000 0000001`.

| Option | Type | Default | Purpose |
|---|---|---|---|
| `enable` | boolean | `true` | Render the block's fields; `false` renders only `off` |
| `mode` | null or string | `null` | `WIDTHxHEIGHT@REFRESH`, or `null` for auto-detection |
| `modeline` | null or string | `null` | Modeline with nine timing numbers followed by bare sync flags |
| `scale` | null or positive number | `null` | Logical-pixel scale, or `null` for Ciri's guess |
| `position` | null or `{ x, y }` | `null` | Top-left position in logical coordinates |
| `position.x` | integer | required | Logical-pixel X |
| `position.y` | integer | required | Logical-pixel Y |
| `transform` | one of `normal`, `90`, `180`, `270`, `flipped`, `flipped-90`, `flipped-180`, `flipped-270` | `"normal"` | Counter-clockwise rotation |

For `modeline`, the trailing sync flags are quoted for KDL and the nine timing numbers pass
through unchanged.

### `programs.ciri.binds.<name>`

A value may be a plain string (the raw action, with no title or flags) or an attribute set
with the following options.

| Option | Type | Default | Purpose |
|---|---|---|---|
| `action` | string | required | Action written verbatim inside the bind's `{ }` block |
| `hotkeyOverlayTitle` | null or string | `null` | Label for Ciri's hotkey overlay; `null` omits the field |
| `allowWhenLocked` | boolean | `false` | Whether the bind fires while the session is locked |
| `repeat` | boolean | `true` | Whether holding the key repeats the action |
| `allowInhibiting` | boolean | `true` | Whether an inhibiting application may swallow the bind |

A flag is written only when it differs from Ciri's default.

## NixOS module: `programs.ciri`

| Option | Type | Default | Purpose |
|---|---|---|---|
| `programs.ciri.enable` | boolean | `false` | Install and register the complete Ciri runtime |
| `programs.ciri.package` | package | this flake's `packages.<system>.ciri` | Ciri runtime package to install |

When enabled, the module adds `cfg.package`, `xdg-desktop-portal-gnome`,
`xdg-desktop-portal-gtk`, and `xwayland-satellite` to `environment.systemPackages`, adds the
package to `services.displayManager.sessionPackages`, enables `xdg.portal` with the GNOME and
GTK portals plus `configPackages = [ cfg.package ]`, and — only when
`nixdesktop.launcher.compositors` exists — registers `nixdesktop.launcher.compositors.ciri`.

## system-manager module: `nixciri`

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixciri.enable` | boolean | `false` | Install and register the complete Ciri runtime |
| `nixciri.package` | package | this flake's `packages.<system>.ciri` | Ciri package installed by store path and registered with nixdesktop |

When enabled, the module registers `nixdesktop.launcher.compositors.ciri`, adds the package to
`environment.systemPackages`, delegates `xdg-desktop-portal-gnome`, `xdg-desktop-portal-gtk`,
and `xwayland-satellite` to `nixarch.packages.pacman`, and writes
`/etc/xdg-desktop-portal/ciri-portals.conf` with `replaceExisting = true` and the preferred
portal backends `gnome;gtk;`.

## Usage

Home Manager, minimal configuration:

```nix
{
  imports = [ inputs.nixciri.homeManagerModules.ciri ];

  programs.ciri = {
    enable = true;
    package = inputs.nixciri.packages.${pkgs.stdenv.hostPlatform.system}.ciri;

    outputs."eDP-1" = {
      mode = "1920x1080@60";
      scale = 1.0;
    };

    binds."Mod+Return" = {
      action = ''spawn "foot"'';
      hotkeyOverlayTitle = "Open a terminal";
    };
  };
}
```

A translated layout and session require the sibling modules that declare them:

```nix
{
  imports = [ inputs.nixciri.homeManagerModules.ciri ];

  programs.ciri = {
    enable = true;
    layout = "docked";     # requires nixdisplay.layouts.docked
    session = "primary";   # requires nixdesktop.sessions.primary
    package = inputs.nixciri.packages.${pkgs.stdenv.hostPlatform.system}.ciri;
  };
}
```

NixOS:

```nix
{
  imports = [ inputs.nixciri.nixosModules.ciri ];
  programs.ciri.enable = true;
}
```

system-manager:

```nix
{
  imports = [ inputs.nixciri.systemManagerModules.ciri ];
  nixciri.enable = true;
}
```

## Neutral contracts

The Home Manager module reads sibling options defensively. A missing namespace renders
nothing and does not fail evaluation; naming an entry that cannot be resolved does fail.

| Contract | Ciri translation | When absent |
|---|---|---|
| `nixdesktop.startup` | one `spawn-sh-at-startup "..."` line per entry | nothing rendered |
| `nixdisplay.layouts.<name>` | typed `output "..." {}` blocks | Ciri auto-detects outputs |
| `nixdisplay.monitors.<name>` | identity and alias match blocks for `match = "identity"` entries | only needed by identity layouts |
| `nixdesktop.sessions.<name>` | one `render-drm-device` line and one `ignore-drm-device` line per denied device | no device restriction |
| `nixgpu.stableDevicePaths.devices` | `/dev/dri/by-path/*` values for each named device | only needed by a selected session |

Every `nixdisplay.layouts.<name>.outputs` entry addressed `match = "connector"` becomes one
block keyed by its connector. An entry addressed `match = "identity"` becomes one block per
identity variant: the monitor's own `identifier` and the `identifier` of each alias. The
`transform` value passes through unchanged because nixdisplay and Ciri both use the
counter-clockwise `wl_output` vocabulary. Modeline sync flags are quoted; the nine timing
fields are unchanged.

`nixgpu` device names are resolved to stable paths at evaluation time. `renderPath` is
preferred and `cardPath` is used when no render node exists. Ciri reads `config.kdl` from
disk, so a bare device name would parse but restrict nothing.

Validation rules enforced by assertions:

- workspace names are unique case-insensitively;
- a named `layout` exists in `nixdisplay.layouts`, and each identity-matched output names a
  monitor declared in `nixdisplay.monitors`;
- a named `session` exists in `nixdesktop.sessions`;
- setting `session` also requires `package`, and `package.version` must be at least `25.11`,
  the first version with the `ignore-drm-device` key;
- every device named by the session exists in `nixgpu.stableDevicePaths.devices` and declares
  an `address`.

The `debug` block, and both of its keys, belong to the inherited unstable namespace and are
not covered by upstream's config stability policy. The generated file carries a comment
marking this, and the version assertion above turns an incompatible Ciri upgrade into an
evaluation failure.

## Checks and tests

Every check is a `checks.<system>` flake output.

| Check | Systems | Verifies |
|---|---|---|
| `startup-contract` | `x86_64-linux`, `aarch64-linux` | evaluates the Home Manager module against a stub; `nixdesktop.startup` becomes `spawn-sh-at-startup`; the module evaluates and renders nothing extra without nixdesktop; the readiness bridge is set; no binds, locker, OSD, polkit, input, layout, workspace, or window-rule policy is invented; both renders are non-empty |
| `output-contract` | `x86_64-linux`, `aarch64-linux` | workspace uniqueness and declaration order, output block shape and quoting, `off` blocks, modeline requoting, all eight transforms, alias variants of identity monitors, connector entries, session paths for render and card nodes, the assertion and warning paths for unresolved names and versions, and the quiet baseline |
| `no-retired-names` | `x86_64-linux`, `aarch64-linux` | `ripgrep` fails on retired Niri-era public names in the repository source |
| `arch-integration` | `x86_64-linux`, `aarch64-linux` | evaluates the system-manager module against stubs: descriptor contents, operator command on the system path, the three pacman companions, the portal file, and the fully disabled state |
| `nixos-integration` | `x86_64-linux`, `aarch64-linux` | evaluates the NixOS module standalone and with a nixdesktop launcher stub, checking the installed set and the registered descriptor |
| `output-accepted` | `x86_64-linux` | renders a broad fixture and runs the packaged Ciri validator on it, after a poison config proves the validator rejects bad input in the sandbox |
| `runtime-nested-vm` | `x86_64-linux` | boots a NixOS VM, checks the packaged product's files, runs the packaged binary against the fixture, starts it nested under a headless Weston parent, proves the newly created IPC socket, queries outputs over it, and moves real client windows through empty named workspaces in both directions |
| `runtime-tty-software-vm` | `x86_64-linux` | boots a NixOS VM using seatd and a virtual DRM device, starts the packaged binary on a TTY with `LIBGL_ALWAYS_SOFTWARE=1`, and requires the software-EGL fallback message, the disabled dma-buf/DRM-leasing message, no `NoDevice` error, and one newly created IPC socket |

`output-accepted` and the two VM tests are narrowed to `x86_64-linux` because they build and
run real binaries; the VM tests exist for that system only.

`runtime-nested-vm` and `runtime-tty-software-vm` start virtual machines and are not in `checks`: they are in
`lib.checkSets.on-demand.<system>`, which neither `nix flake check` nor a CI job builds. By hand:
`nix build .#lib.checkSets.on-demand.x86_64-linux.runtime-nested-vm`.

The shell scripts under `.ci/` drive the same checks on the build service: `.ci/ccid.toml`
declares the `verify` job (`native` and `list` selections, on push to `main`, pull requests,
and manual dispatch) and the `heavy` job (`all-systems`, manual dispatch only), both on a
`linux` runner through `.ci/run-cached.sh`. The generated adapters are
`.forgejo/workflows/ci.yml` and `.forgejo/workflows/heavy.yml`. Locally, the checks are
ordinary flake checks and can be evaluated or built with `nix flake check`; the two VM tests are started by hand (see above).

## Licence

Outbound licence is `MIT OR Apache-2.0`. See `LICENSE-MIT` and `LICENSE-APACHE`; every source file carries `SPDX-License-Identifier: MIT OR Apache-2.0`.
