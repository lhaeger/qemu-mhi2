#!/usr/bin/env bash
# Build QEMU, the graphics bridge and Skoda P4526/MU1440 emulator media.
# Mirrors tools/mhi2/build_audi.py, which refuses the experimental Skoda
# profile, but reads the already extracted firmware directory and uses the
# enlarged eMMC template from relayout_emmc.py. Emulator media only.
set -euo pipefail

emu=/Volumes/Daten/Temp/MIB/emulator
# shellcheck source=/dev/null
source "$emu/env.sh"
repo="$emu/qemu-mhi2"
scripts="$repo/tools/mhi2"
firmware=/Volumes/Daten/Temp/MIB/MHI2_ER_SKG13_P4526_MU1440
bootstrap="$emu/bootstrap/bootstrap-v1"
template="$emu/media-base/emmc-skoda-template.raw"
out="${1:-$emu/skoda-build}"
jobs=10

step() { printf '\n=== %s\n' "$*"; }

for f in "$template" "$bootstrap/nor.bin" "$bootstrap/iram.bin" "$firmware/metainfo2.txt"; do
    [[ -f "$f" ]] || { echo "Missing input: $f" >&2; exit 1; }
done
mkdir -p "$out"

if [[ ! -x "$out/qemu/qemu-system-arm" ]]; then
    step "QEMU dependencies"
    (cd "$scripts" && python -c 'import sys; from pathlib import Path; import build_audi; build_audi.build_dependencies(Path(sys.argv[1]))' "$out/dependencies")
    step "QEMU configure and build"
    mkdir -p "$out/qemu"
    (cd "$out/qemu" && "$repo/configure" --target-list=arm-softmmu --disable-docs \
        --disable-sdl --disable-gtk --disable-fuse --disable-werror --disable-rust \
        --enable-libusb --enable-slirp --python="$(command -v python)")
    ninja -C "$out/qemu" -j "$jobs" qemu-system-arm
fi

if [[ ! -x "$out/bridge/mhi2-glhost" ]]; then
    step "Graphics bridge"
    MHI2_BUILD_LIBRARIES_ONLY=1 MHI2_BUILD_DIR="$out/bridge" \
        MHI2_ARM_CC=arm-none-eabi-gcc MHI2_ARM_LD=arm-none-eabi-ld \
        bash "$scripts/glforward/build_local.sh"
fi

media="$out/media"
mkdir -p "$media"
if [[ ! -d "$media/base" ]]; then
    step "Boot media (NOR, IRAM, eMMC)"
    python "$scripts/prepare.py" --extracted "$firmware" \
        --base-nor "$bootstrap/nor.bin" --base-iram "$bootstrap/iram.bin" \
        --base-emmc "$template" --output "$media/base"
fi
if [[ ! -d "$media/main-ifs" ]]; then
    step "Main IFS"
    python "$scripts/extract_main_ifs.py" \
        "$firmware/MMX2/mifs-stage2/70/default/mifs-stage2.img" "$media/main-ifs"
fi
if [[ ! -d "$media/ui" ]]; then
    step "UI media"
    python "$scripts/prepare_ui.py" --base "$media/base" --main-ifs "$media/main-ifs" \
        --app "$firmware/MMX2/app/70/default/app.img" --formatted-disk "$template" \
        --bridge-dir "$out/bridge" --output "$media/ui"
    # Fields skoda_profile.validate_media requires.
    python - "$media/ui/ui-manifest.json" <<'EOF'
import json, sys
path = sys.argv[1]
m = json.load(open(path))
m.update(firmware_profile='skoda-skg13-p4526', firmware_mu='1440', emulator_only=True)
json.dump(m, open(path, 'w'), indent=2)
EOF
fi

step "Launcher"
cat > "$out/run.sh" <<EOF
#!/usr/bin/env bash
# Start the Skoda emulator session. Extra arguments go to launch_ui.py
# (e.g. --headless, --media <dir>). MHI2_SNAPSHOT=off makes eMMC writes persist.
set -euo pipefail
source "$emu/env.sh"
here="$out"
export QEMU_SYSTEM_ARM="\$here/qemu/qemu-system-arm"
export MHI2_GLHOST="\$here/bridge/mhi2-glhost"
export MHI2_SKODA_INPUT_EXPERIMENT=1
# Columbus panel is 1280x640; the bridge otherwise falls back to 800x480.
export MHI2_GL_MAIN_WIDTH=1280 MHI2_GL_MAIN_HEIGHT=640
export MHI2_SKODA_OSCILLATOR_12MHZ="\${MHI2_SKODA_OSCILLATOR_12MHZ:-0}"
media="\$here/media/ui"
args=()
while [[ \$# -gt 0 ]]; do
    if [[ "\$1" == --media ]]; then media="\$2"; shift 2; else args+=("\$1"); shift; fi
done
exec bash "$scripts/run_ui.sh" --firmware skoda-skg13-p4526 --media "\$media" "\${args[@]+"\${args[@]}"}"
EOF
chmod 755 "$out/run.sh"
echo "Ready: bash $out/run.sh"
