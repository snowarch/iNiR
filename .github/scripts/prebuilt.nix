# Every binary sdata/prebuilt.json pins, built as the package does, without and with WebEngine.
let
  pkgs = import (fetchTarball "https://github.com/NixOS/nixpkgs/archive/nixos-unstable.tar.gz") { };
  build = withWebEngine: import ../../nix/prebuilt.nix { inherit pkgs withWebEngine; };
in
(build false).parts ++ [ (build false).inir-cli (build true).qs-rs ]
