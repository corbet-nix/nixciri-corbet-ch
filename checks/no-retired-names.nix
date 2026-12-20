# SPDX-License-Identifier: MIT OR Apache-2.0
{ pkgs, src }:

pkgs.runCommand "nixciri-no-retired-names"
  {
    inherit src;
    nativeBuildInputs = [ pkgs.ripgrep ];
  }
  ''
    # Upstream's IPC names are not retired: the packaged binary still reads
    # NIRI_SOCKET and creates niri.*.sock, so those stay out of this list.
    retired='nixniri|home/niri[.]nix|[.]config/niri|niri/config[.]kdl|homeManagerModules[.]niri|niri[.]service'

    if rg -n --hidden \
      --glob '!**/checks/no-retired-names.nix' \
      --glob '!flake.lock' \
      "$retired" "$src"; then
      echo "FAIL: a retired public compositor name remains in nixciri."
      exit 1
    fi

    touch "$out"
  ''
