#!/usr/bin/env bash
# Optional Depth Anything V2 Small model + ONNX Runtime. Nothing downloads
# during rendering or ordinary setup/update. This installer is opt-in.
set -euo pipefail
dest=${1:-${XDG_DATA_HOME:-$HOME/.local/share}/inir/models/wallpaper-depth}
if [[ -e "$dest" || -L "$dest" ]]; then
    echo "Depth pack already exists: $dest" >&2
    exit 1
fi
case "$(uname -m)" in
    x86_64) arch=x64; runtime_hash=bb169b7e374731730d2ae406fb39de7be4b315f413a9132efe896261c31bb503 ;;
    aarch64) arch=aarch64; runtime_hash=81a46251dd90da4122f4b9ceb4433f836fbc79ee1eddffca7c09033af81a1939 ;;
    *) echo "No supported depth runtime for this architecture" >&2; exit 77 ;;
esac
model_revision=4472b7362082ad9968fee890ca0f1e5aca36b93d
model_hash=afb6a5c28f3b6bf1618c6e43f02073ef9dfdc70e937502d51603e57b0a1df10c
runtime_version=1.32.0
mkdir -p "$(dirname -- "$dest")"
stage=$(mktemp -d "$(dirname -- "$dest")/.wallpaper-depth.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
fetch() { curl --proto '=https' --fail --location --retry 2 --max-time 180 -o "$1" "$2"; }
fetch "$stage/depth.onnx" "https://huggingface.co/onnx-community/depth-anything-v2-small/resolve/$model_revision/onnx/model.onnx"
printf '%s  %s\n' "$model_hash" "$stage/depth.onnx" | sha256sum -c -
fetch "$stage/runtime.tgz" "https://github.com/microsoft/onnxruntime/releases/download/v$runtime_version/onnxruntime-linux-$arch-$runtime_version.tgz"
printf '%s  %s\n' "$runtime_hash" "$stage/runtime.tgz" | sha256sum -c -
tar -xzf "$stage/runtime.tgz" -C "$stage" --strip-components=1
rm -- "$stage/runtime.tgz"
fetch "$stage/DEPTH-LICENSE.txt" https://www.apache.org/licenses/LICENSE-2.0.txt
printf '%s\n' "Depth Anything V2 Small (Apache-2.0), Depth Anything authors." "ONNX export: https://huggingface.co/onnx-community/depth-anything-v2-small/tree/$model_revision" "SHA256: $model_hash" > "$stage/DEPTH-MODEL.txt"
[[ -s "$stage/depth.onnx" && -e "$stage/lib/libonnxruntime.so" && -s "$stage/VERSION_NUMBER" ]]
mv -T --no-clobber -- "$stage" "$dest"
[[ ! -d "$stage" ]] || { echo "Destination appeared during install" >&2; exit 1; }
echo "Depth pack installed: $dest"
