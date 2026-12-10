#!/usr/bin/env bash
# build-kernel.sh — сборка ядра Oppo Watch 46mm (Beluga, msm8909w)
# Использование: ./build-kernel.sh [branch]
#   branch по умолчанию: oppo/msm8909w_p_9.0_beluga
set -euo pipefail

BRANCH="${1:-oppo/msm8909w_p_9.0_beluga}"
REPO_URL="https://github.com/Mashopy/android_kernel_oppo_msm8909w.git"
SRC_DIR="android_kernel_oppo_msm8909w"

echo "==> Branch: $BRANCH"

if [ ! -d "$SRC_DIR/.git" ]; then
    echo "==> Клонирую ядро..."
    git clone -b "$BRANCH" --depth=1 "$REPO_URL" "$SRC_DIR"
fi

cd "$SRC_DIR"
git fetch origin "$BRANCH" || true
git checkout "$BRANCH" || true

CROSS="${CROSS_COMPILE:-arm-linux-gnueabi-}"
export ARCH=arm
export CROSS_COMPILE="$CROSS"

echo "==> Проверяю тулчейн: ${CROSS}gcc"
if ! command -v "${CROSS}gcc" >/dev/null 2>&1; then
    echo "ОШИБКА: тулчейн ${CROSS}gcc не найден."
    echo "Установите: sudo apt install gcc-arm-linux-gnueabi"
    exit 1
fi

echo "==> Конфигурация (beluga-perf_defconfig)..."
make beluga-perf_defconfig

echo "==> Сборка zImage..."
make -j"$(nproc)" zImage

echo
echo "Готово: $SRC_DIR/arch/arm/boot/zImage"
echo "DTB для 46mm: arch/arm/boot/dts/qcom/sdw3100-msm8909w-oppo-hwid-5.dtb"
