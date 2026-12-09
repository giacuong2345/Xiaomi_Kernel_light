#!/bin/bash
#
# Build script for Xiaomi_Kernel_light (MT6833 / 4.19)
# Devices: POCO M4 5G / Redmi 10 5G / Redmi 11 Prime 5G / Redmi Note 11E (light)
#
# Usage: bash build_kernel.sh [ksu] [droidspaces] [aosp|miui]
#   ksu          : integrate KernelSU (BakaSU) + SuSFS + NoMount
#   droidspaces  : enable Droidspaces (LXC/Docker) kernel options
#   aosp|miui    : build only one flavour (default: both)
#   nolto        : disable Clang LTO/CFI (faster build, for testing)
#

set -e

DEVICE_NAME="light"
export DEVICE_NAME
DEFCONFIG="light_defconfig"
DEFCONFIG_PATH="arch/arm64/configs/${DEFCONFIG}"

ENABLE_KSU=0
ENABLE_DROIDSPACES=0
DISABLE_LTO=0
ENABLE_GPU_OC=0
TARGET_OS="both"

for arg in "$@"; do
    case "$arg" in
        light) ;; # accepted for compatibility with the sm8250 script syntax
        ksu) ENABLE_KSU=1 ;;
        droidspaces) ENABLE_DROIDSPACES=1 ;;
        nolto) DISABLE_LTO=1 ;;
        gpuoc) ENABLE_GPU_OC=1 ;;
        miui|hyperos) TARGET_OS="miui" ;;
        aosp) TARGET_OS="aosp" ;;
        *) echo "[!] Unknown argument: $arg"; exit 1 ;;
    esac
done

# ==========================================
# Configuration & Environment
# ==========================================
KERNEL_DIR="$(pwd)"
TOOLCHAIN_BIN="${TOOLCHAIN_BIN:-$HOME/zyc-clang/bin}"

export PATH="${TOOLCHAIN_BIN}:${PATH}"
export ARCH="arm64"
export SUBARCH="arm64"
export CROSS_COMPILE="aarch64-linux-gnu-"
export CROSS_COMPILE_ARM32="arm-linux-gnueabi-"
export KBUILD_BUILD_USER="${KBUILD_BUILD_USER:-light}"
export KBUILD_BUILD_HOST="${KBUILD_BUILD_HOST:-github-actions}"

CC_CMD="clang"
if command -v ccache >/dev/null 2>&1; then
    export CCACHE_DIR="${CCACHE_DIR:-$HOME/.cache/ccache_mikernel}"
    mkdir -p "$CCACHE_DIR"
    CC_CMD="ccache clang"
fi

echo "[*] Checking Clang version..."
clang --version || { echo "[!] Clang not found at ${TOOLCHAIN_BIN}."; exit 1; }

# ==========================================
# KernelSU (BakaSU) + SuSFS + NoMount Setup
# ==========================================
if [ "$ENABLE_KSU" -eq 1 ]; then
    echo "==========================================="
    echo " [*] Initializing KernelSU (BakaSU) Setup"
    echo "==========================================="
    rm -rf KernelSU drivers/kernelsu
    curl -LSs "https://raw.githubusercontent.com/Baka-SU/BakaSU/main/kernel/setup.sh" | bash
    echo "[+] KernelSU (BakaSU) setup finished."

    # Expose SUSFS getpriority UID filter (present in kernel code but missing
    # from BakaSU Kconfig).
    if [ -f "KernelSU/kernel/Kconfig" ] && ! grep -q "KSU_SUSFS_PRIORITY_UID_FILTER" KernelSU/kernel/Kconfig; then
        python3 - <<'PYEOF'
import sys
p = "KernelSU/kernel/Kconfig"
s = open(p).read()
block = '''
config KSU_SUSFS_PRIORITY_UID_FILTER
    bool "Enable getpriority/setpriority/ioprio UID filter"
    depends on KSU_SUSFS
    default y
    help
        - Hide UIDs (10000-19999) from getpriority/setpriority/ioprio_set
          syscalls, preventing apps from enumerating existing UIDs.
'''
idx = s.rfind("\nendmenu\n")
if idx == -1:
    sys.exit("endmenu not found")
s = s[:idx] + "\n" + block + s[idx:]
open(p, "w").write(s)
PYEOF
        echo "  [i] Added KSU_SUSFS_PRIORITY_UID_FILTER to BakaSU Kconfig"
    fi

    if [ -n "${BAKASU_PIN_SHA:-}" ] && [ -d "KernelSU/.git" ]; then
        echo " [i] Pinning BakaSU to $BAKASU_PIN_SHA"
        git -C KernelSU reset --hard "$BAKASU_PIN_SHA"
    fi

    echo "==========================================="
    echo " [*] Initializing NoMount Setup"
    echo "==========================================="
    curl -LSs "https://raw.githubusercontent.com/maxsteeel/nomount/refs/heads/dev/kernel/setup.sh" | bash -s master
    echo "[+] NoMount setup finished."

    if [ -d "KernelSU/.git" ]; then
        KSU_LOCAL_VERSION=$(git -C KernelSU rev-list --count HEAD 2>/dev/null || echo "0")
        BAKASU_VERSION_CODE=$((30000 + KSU_LOCAL_VERSION + 700))
        BAKASU_TAG_NAME=$(git -C KernelSU describe --abbrev=0 --tags 2>/dev/null || echo "v4.1.0")
        BAKASU_COMMIT_SHA=$(git -C KernelSU rev-parse --short=8 HEAD 2>/dev/null || echo "unknown")
        echo "${BAKASU_TAG_NAME}-${BAKASU_COMMIT_SHA}" > .bakasu_version
        echo "$BAKASU_VERSION_CODE" > .bakasu_version_code
        echo " [i] BakaSU version: ${BAKASU_TAG_NAME}-${BAKASU_COMMIT_SHA} (code $BAKASU_VERSION_CODE)"
    fi
fi

# ==========================================
# Baseband-guard Setup
# ==========================================
echo "==========================================="
echo " [*] Initializing Baseband-guard Setup"
echo "==========================================="
if [ ! -d security/baseband-guard ]; then
    wget -qO- https://github.com/vc-teahouse/Baseband-guard/raw/main/setup.sh | bash
fi
sed -i '/^config LSM$/,/^help$/{ /^[[:space:]]*default/ { /baseband_guard/! s/selinux/selinux,baseband_guard/ } }' security/Kconfig
echo "[+] Baseband-guard setup finished."

# ==========================================
# AnyKernel3 Setup
# ==========================================
echo "==========================================="
echo " [*] Initializing AnyKernel3 Workspace"
echo "==========================================="
rm -rf anykernel
git clone https://github.com/osm0sis/AnyKernel3 -b master --single-branch --depth=1 anykernel
rm -rf anykernel/.git anykernel/.github anykernel/README.md anykernel/modules anykernel/patch anykernel/ramdisk
bash "${KERNEL_DIR}/patch_ak3.sh" "anykernel/anykernel.sh"

# ==========================================
# Build Function
# ==========================================
build_target() {
    local OS_TYPE=$1
    echo "==========================================="
    echo " Starting Kernel Compilation for ${DEVICE_NAME} (Target: $OS_TYPE)"
    echo "==========================================="

    local OUT_DIR="${KERNEL_DIR}/out_${OS_TYPE}"
    local MAKE_OPTS=(
        -j"$(nproc)"
        O="${OUT_DIR}"
        ARCH="${ARCH}"
        SUBARCH="${SUBARCH}"
        LLVM=1
        LLVM_IAS=1
        CC="${CC_CMD}"
        HOSTCC="${CC_CMD}"
        CROSS_COMPILE="${CROSS_COMPILE}"
        CROSS_COMPILE_ARM32="${CROSS_COMPILE_ARM32}"
    )

    rm -rf "${OUT_DIR}"
    mkdir -p "${OUT_DIR}"

    echo "[*] Making defconfig: ${DEFCONFIG}..."
    make "${MAKE_OPTS[@]}" "${DEFCONFIG}"

    local CFG="scripts/config --file ${OUT_DIR}/.config"

    # ---- Features ported from android_kernel_xiaomi_sm8250_new ----
    echo "[*] Injecting feature configuration..."
    $CFG \
        -e TCP_CONG_ADVANCED \
        -e TCP_CONG_BBR3 \
        -e DEFAULT_BBR3 \
        --set-str DEFAULT_TCP_CONG bbr3 \
        -e NET_SCH_FQ \
        -e MQ_IOSCHED_ADIOS \
        -e MQ_IOSCHED_DEFAULT_ADIOS \
        -e NTSYNC \
        -e CRYPTO_LZ4KDR \
        -e CPU_FREQ_GOV_REFLEX \
        -e SCHED_BORE \
        -e SCHED_POC_SELECTOR \
        --set-val ANON_MIN_KBYTES 131072 \
        --set-val CLEAN_LOW_KBYTES 524288 \
        --set-val CLEAN_MIN_KBYTES 204800 \
        -e BBG

    if [ "$ENABLE_GPU_OC" -eq 1 ]; then
        echo "[*] Enabling GPU overclock (1068 MHz)..."
        $CFG -e LIGHT_GPU_OC
    fi

    if [ "$DISABLE_LTO" -eq 1 ]; then
        echo "[*] Disabling LTO/CFI..."
        $CFG -d LTO_CLANG -e LTO_NONE -d CFI_CLANG
    fi

    if [ "$ENABLE_KSU" -eq 1 ]; then
        echo "[*] Injecting KernelSU & SUSFS & NoMount configurations..."
        $CFG \
            -e KSU \
            -e KSU_SUSFS \
            -e KSU_SUSFS_PRIORITY_UID_FILTER \
            -e NOMOUNT
    fi

    if [ "$OS_TYPE" == "miui" ]; then
        echo "[*] Injecting MIUI/HyperOS specific configurations..."
        $CFG -d REKERNEL -d REKERNEL_NETWORK -e VPNHIDE
    fi

    if [ "$OS_TYPE" == "aosp" ]; then
        echo "[*] Injecting AOSP specific configurations..."
        $CFG -e REKERNEL -e REKERNEL_NETWORK -e VPNHIDE
    fi

    if [ "$ENABLE_DROIDSPACES" -eq 1 ]; then
        echo "[*] Injecting Droidspaces configurations..."
        curl -LSs "https://raw.githubusercontent.com/JackA1ltman/NonGKI_Kernel_Build_2nd/mainline/Patches/Droidspaces/droidspaces.config" \
            -o "${KERNEL_DIR}/.droidspaces.config"
        cat "${KERNEL_DIR}/.droidspaces.config" >> "${OUT_DIR}/.config"
    fi

    make "${MAKE_OPTS[@]}" olddefconfig

    echo "[*] Building kernel..."
    make "${MAKE_OPTS[@]}"

    local IMG="${OUT_DIR}/arch/arm64/boot/Image.gz"
    if [ -f "$IMG" ]; then
        echo "[+] $OS_TYPE Build Successful!"
        rm -rf anykernel/kernels
        mkdir -p "anykernel/kernels/${OS_TYPE}"
        cp "$IMG" "anykernel/kernels/${OS_TYPE}/Image.gz"

        local KSU_ZIP_STR="NoKernelSU"
        [ "$ENABLE_KSU" -eq 1 ] && KSU_ZIP_STR="BakaSU-SuSFS-NoMount"
        local GIT_COMMIT_ID=$(git rev-parse --short=8 HEAD 2>/dev/null || echo "unknown")
        [ "$ENABLE_GPU_OC" -eq 1 ] && KSU_ZIP_STR="${KSU_ZIP_STR}_GPUOC"
        local OS_UPPER=$(echo "$OS_TYPE" | tr '[:lower:]' '[:upper:]')
        local ZIP_FILENAME="Light_${OS_UPPER}_${DEVICE_NAME}_${KSU_ZIP_STR}_$(date +'%Y%m%d_%H%M%S')_anykernel3_${GIT_COMMIT_ID}.zip"

        pushd anykernel > /dev/null
        zip -r9 "$ZIP_FILENAME" ./* -x .git .gitignore ./*.zip > /dev/null
        mv "$ZIP_FILENAME" ../
        popd > /dev/null
        echo "[+] Packed: $ZIP_FILENAME"
    else
        echo "[-] $OS_TYPE Build Failed. Image.gz not found."
        exit 1
    fi
}

if [ "$TARGET_OS" == "aosp" ] || [ "$TARGET_OS" == "both" ]; then
    build_target "aosp"
fi
if [ "$TARGET_OS" == "miui" ] || [ "$TARGET_OS" == "both" ]; then
    build_target "miui"
fi

command -v ccache >/dev/null 2>&1 && ccache -s || true
echo "[+] All requested builds completed!"
