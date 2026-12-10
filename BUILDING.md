# Подробное руководство по сборке

Пошаговые инструкции для сборки ядра и системы для Oppo Watch 46mm (Beluga).

---

## 0. Что понадобится

- Linux-машина (Ubuntu 20.04+ / Debian / WSL2), 50+ ГБ диска, 8+ ГБ RAM
- Сам девайс **Oppo Watch 46mm** + зарядка/док с USB
- `adb` и `fastboot` (пакет `android-tools-adb`, `android-tools-fastboot`)
- ARM-тулчейн для ядра (см. ниже)

---

## 1. Сборка ядра

### 1.1 Тулчейн

Для ядра 3.18 (msm8909, ARMv7) нужен старый тулчейн. Подойдёт
`arm-linux-gnueabi-` (32-битный userspace) или `arm-eabi-` из Android NDK r14–r17:

```sh
# Debian/Ubuntu
sudo apt install gcc-arm-linux-gnueabi device-tree-compiler bc
```

### 1.2 Клонирование и сборка

```sh
git clone -b oppo/msm8909w_p_9.0_beluga \
    https://github.com/Mashopy/android_kernel_oppo_msm8909w.git
cd android_kernel_oppo_msm8909w

export ARCH=arm
export CROSS_COMPILE=arm-linux-gnueabi-

make beluga-perf_defconfig
make -j$(nproc) zImage
```

Готовое ядро: `arch/arm/boot/zImage`.

> **Альтернатива:** ветка `rebase/lineage-20` — ребейз на более свежий код
> (Lineage 20), если нужен современный userspace. Для стокового Wear OS
> используйте `oppo/msm8909w_p_9.0_beluga`.

### 1.3 Сборка boot.img

Нужен `mkbootimg` (из AOSP `system/tools/mkbootimg`) + `mkdtimg` для dtb:

```sh
# упаковать dtb из arch/arm/boot/dts/qcom/sdw3100-msm8909w-oppo-hwid-5.dtb
mkdtimg create dtb.img arch/arm/boot/dts/qcom/sdw3100-msm8909w-oppo-hwid-5.dtb

mkbootimg \
  --kernel arch/arm/boot/zImage \
  --dt dtb.img \
  --base 0x80000000 \
  --ramdisk_offset 0x01000000 \
  --pagesize 2048 \
  -o boot.img
```

> Точные адреса (base/offset) берите из стокового boot.img:
> `unpackbootimg boot.img` или `mkbootimg --dump` над оригиналом.

---

## 2. Сборка AsteroidOS (полная система, опционально)

AsteroidOS — полностью свободная замена Wear OS для этого чипа. Сборка
занимает несколько часов.

```sh
git clone https://github.com/MagneFire/asteroid.git
cd asteroid

./prepare-build.sh beluga
bitbake asteroid-image
```

Результат — flashable-образ в `build/tmp*/deploy/images/beluga/`.

Слой Beluga (ядро, патчи, конфиг машины) подключается автоматически через
манифест. Если нужно собрать вручную:

```sh
# добавить слой в bblayers.conf
# bitbake-layers add-layer <путь>/meta-beluga-hybris
```

---

## 3. Подготовка /system (для libhybris)

Это нужно, чтобы поднять стоковые бинарники Wear OS поверх пересобранных
открытых компонентов (bionic, GPU). Подробности — в
`README-system-dir.md` репозитория `MagneFire/meta-beluga-hybris`.

Краткая последовательность:

1. Включить ADB на часах: `adb reboot bootloader` → fastboot.
2. Даунгрейд на известную версию прошивки (необходимо для стабильности):
   ```sh
   fastboot flash boot boot.img
   fastboot flash recovery recovery.img
   fastboot flash system system.img
   fastboot flash userdata userdata.img
   fastboot flash cache cache.img
   fastboot -w
   ```
3. Вытащить системные файлы:
   ```sh
   adb pull /system/ system
   adb pull /firmware/ firmware
   ```
4. Скопировать firmware и поправить симлинки GPU (детали в README-system-dir.md).
5. Пересобрать bionic/GPU с флагом QCOM_BSP:
   ```sh
   repo init -u https://github.com/MagneFire/android_manifest -b nougat-mr1.8-release
   repo sync
   . build/envsetup.sh
   export TARGET_USES_QCOM_BSP=true
   export TARGET_BOARD_PLATFORM=msm8909
   export QCOM_BOARD_PLATFORMS=msm8909
   mmma hardware/qcom/display/msm8909/
   ```

---

## 4. Быстрая проверка (без прошивки)

Если устройство в fastboot:

```sh
fastboot getvar all           # посмотреть текущие параметры
fastboot boot boot.img         # временно загрузить кастомное ядро (если позволяет загрузчик)
fastboot devices
```

---

## Типичные проблемы

| Проблема | Решение |
|---|---|
| `fastboot` не видит часы | Проверить драйвер USB, попробовать `sudo`, другой кабель/порт |
| Ошибка сборки dtc | `apt install device-tree-compiler`, версия dtc ≥ 1.4 |
| Ядро не грузится | Сверить base/offset с оригинальным boot.img, проверить hwid (46mm = hwid-5) |
| Сборка AsteroidOS падает на bitbake | Обновить слои, проверить `MACHINE=beluga`, использовать Python 3.8–3.11 |
