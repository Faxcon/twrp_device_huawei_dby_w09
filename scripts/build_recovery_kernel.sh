#!/usr/bin/env bash
# Build the TWRP recovery kernel: the LineageOS 19.1 kernel branch plus one patch that makes SELinux
# permissive. The patch goes only into the copy this script works on, never into a ROM kernel.
#
# usage: build_recovery_kernel.sh <stock recovery.img> <output recovery.img>
#
# KERNEL_DIR     where the kernel is cloned to       (default: ~/dby-w09-twrp-kernel)
# KERNEL_URL     repository or local clone           (default: github.com/Faxcon/dby-w09-4.0)
# KERNEL_BRANCH  branch or tag                       (default: lineage-19.1-4.19.157)
# JOBS           parallel jobs                       (default: all cores)
# Needs clang, aarch64-linux-gnu binutils, flex, bison, bc, python3 and mkbootimg in PATH
# (mkbootimg: out/host/linux-x86/bin of the TWRP tree).
set -euo pipefail

if [ $# -ne 2 ]; then
    sed -n '2,13s/^# \{0,1\}//p' "$0"
    exit 1
fi
STOCK="$(realpath "$1")"
OUTPUT="$(realpath -m "$2")"
HERE="$(cd "$(dirname "$0")/.." && pwd)"
PATCH="$HERE/patches/kernel/0001-selinux-permissive-for-recovery.patch"
KERNEL_DIR="${KERNEL_DIR:-$HOME/dby-w09-twrp-kernel}"
KERNEL_URL="${KERNEL_URL:-https://github.com/Faxcon/dby-w09-4.0.git}"
KERNEL_BRANCH="${KERNEL_BRANCH:-lineage-19.1-4.19.157}"
MARK="$KERNEL_DIR/.git/dby-twrp-kernel"

for tool in clang aarch64-linux-gnu-ld flex bison bc python3 mkbootimg; do
    command -v "$tool" > /dev/null || { echo "ERROR: $tool is not in PATH"; exit 1; }
done

# Work only in a clone made by this script, so that nobody's ROM kernel becomes permissive
if [ -e "$KERNEL_DIR" ] && [ ! -e "$MARK" ]; then
    echo "ERROR: $KERNEL_DIR exists and was not made by this script. Set KERNEL_DIR to a new path."
    exit 1
fi
if [ ! -e "$KERNEL_DIR" ]; then
    git clone --depth=1 -b "$KERNEL_BRANCH" "$KERNEL_URL" "$KERNEL_DIR"
    touch "$MARK"
else
    git -C "$KERNEL_DIR" fetch --depth=1 "$KERNEL_URL" "$KERNEL_BRANCH"
    if git -C "$KERNEL_DIR" apply --reverse --check "$PATCH" 2> /dev/null; then
        git -C "$KERNEL_DIR" apply --reverse "$PATCH"
    fi
    if [ -n "$(git -C "$KERNEL_DIR" status --porcelain --untracked-files=no)" ]; then
        echo "ERROR: $KERNEL_DIR has other changes, not touching them"
        exit 1
    fi
    git -C "$KERNEL_DIR" checkout -q --detach FETCH_HEAD
fi
echo "Kernel: $(git -C "$KERNEL_DIR" log -1 --format='%h %s')"
git -C "$KERNEL_DIR" apply "$PATCH"
grep -q 'return 0; /\* temp recovery permissive \*/' "$KERNEL_DIR/security/selinux/avc.c"
echo "SELinux: permissive (patches/kernel/0001)"

build() {
    make -C "$KERNEL_DIR" O="$KERNEL_DIR/out" ARCH=arm64 LLVM=1 CC=clang HOSTCC=clang \
        CROSS_COMPILE=aarch64-linux-gnu- CLANG_TRIPLE=aarch64-linux-gnu- HOSTCFLAGS=-fcommon \
        KCFLAGS="-Wno-error -fno-builtin-wcslen" "$@"
}
build vendor/dby_w09_defconfig
build LD="aarch64-linux-gnu-ld --noinhibit-exec" -j"${JOBS:-$(nproc)}" Image
gzip -9 -n -c "$KERNEL_DIR/out/arch/arm64/boot/Image" > "$KERNEL_DIR/out/Image.gz"

python3 "$HERE/scripts/pack_recovery_kernel.py" "$KERNEL_DIR/out/Image.gz" "$STOCK" \
    "$KERNEL_DIR/out/scripts/dtc/dtc" "$OUTPUT"
