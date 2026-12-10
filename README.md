# Oppo Watch 46mm — сборка прошивки из исходников

Материалы для сборки прошивки для **Oppo Watch 46mm (первое поколение, 2020)**.

## Характеристики устройства

| Параметр | Значение |
|---|---|
| Кодовое имя | **Beluga** |
| Модели | OW19W1 (46mm), OW19W2 (41mm) |
| SoC | Qualcomm Snapdragon Wear 3100 (**msm8909w**, 4× Cortex-A7) |
| Ядро | Linux 3.18 (Android 9 / Wear OS) |
| Платформа | Wear OS (модификация Android 9 Pie) |
| Экран 46mm | 1.91" AMOLED 402×476 (Visionox, `dsi-panel-visionox-402x476-cmd.dtsi`) |
| Батарея 46mm | 430 мАч (ATL, `fg-gen3-batterydata-atl-opowx64-435mah.dtsi`) |

> Примечание: `beluga.conf` в мета-слое подписан «Skagen Falster 2» — это
> родственная модель на том же чипе и том же экране; имя машины в
> OpenEmbedded — именно `beluga`, и ядро собственное у Oppo Watch.

---

## Что есть в открытом виде (и это работает)

Вопреки распространённому мнению, для этого часов есть **рабочая открытая
цепочка портирования** — проект **AsteroidOS** (свободная ОС для умных часов на
OpenEmbedded + libhybris + Qt5), которую поддерживает мейнтейнер **MagneFire**
(он же портировал Huawei Watch, Skagen Falster 2 и другие часы на msm8909w).

### 1. Ядро

Официальное ядро OPPO Watch (msm8909w) с патчами импортированными из прошивки
`OW19W6AP_11_A.52`, опубликовано на GitHub:

- **Репозиторий:** https://github.com/Mashopy/android_kernel_oppo_msm8909w
- **Ветка (исходная, Android 9):** `oppo/msm8909w_p_9.0_beluga`
- **Ветка (ребейз на Lineage 20 / более свежий):** `rebase/lineage-20`
- **Конфиг ядра:** `arch/arm/configs/beluga-perf_defconfig`
- **Device tree Oppo:** `arch/arm/boot/dts/oppo/sdw3100-msm8909w-oppo-hwid-{3,4,5,a,b}.dts`
  (hwid-5 = 46mm, hwid-3/4 = 41mm)

Это то самое ядро, которое загружается на устройстве: в нём есть
`CONFIG_ARCH_MSM8909`, драйверы экрана Visionox/EverDisplay, батареи ATL/Desay,
сопроцессора Snapdragon Wear 3100 (`sdw3100-msm8909w-oppo-common.dtsi`).

### 2. Порт AsteroidOS (libhybris)

- **Слой OpenEmbedded:** https://github.com/MagneFire/meta-beluga-hybris
  - `conf/machine/beluga.conf` — машина для сборки
  - `recipes-kernel/linux/linux-beluga_n.bb` — рецепт ядра с патчами компиляции
  - `README-system-dir.md` — инструкция по подготовке `/system` из прошивки
- **Базовый манифест Android (для пересборки bionic/GPU):**
  https://github.com/MagneFire/android_manifest (ветка `nougat-mr1.8-release`)

---

## Как это собирается

### Вариант A — полная сборка AsteroidOS (рекомендуется, но долго)

Собирается flashable-образ из исходников целиком (несколько часов):

```sh
./prepare-build.sh beluga
bitbake asteroid-image
```

Инструкция по сборке системы: https://asteroidos.org/wiki/documentation/

### Вариант B — сборка только ядра (быстрее, для кастомного boot.img)

1. Клонировать ядро:
   ```sh
   git clone -b oppo/msm8909w_p_9.0_beluga \
       https://github.com/Mashopy/android_kernel_oppo_msm8909w.git
   cd android_kernel_oppo_msm8909w
   ```
2. Собрать с конфигом beluga:
   ```sh
   export CROSS_COMPILE=<путь к arm-eabi-/arm-linux-gnueabi- тулчейну>
   make beluga-perf_defconfig
   make -j$(nproc) zImage
   ```
3. Собрать boot.img (mkbootimg; раздел boot = `/dev/mmcblk0p29`).

### Вариант C — восстановление стока / подготовка /system для libhybris

Подробно расписано в `README-system-dir.md` мета-слоя: даунгрейд на
известную версию, `adb pull /system`, правка `build.prop`, симлинки на
пересобранные bionic/GPU. Мы это воспроизводим в отдельном документе ниже.

---

## Ограничения (важно прочитать)

1. **Это не «собрать Android 14 под часы».** Официальной разблокировки
   загрузчика у Oppo Watch 1-го поколения нет; загрузка кастомного образа
   идёт через уязвимость/инженерный fastboot, а не через официальный механизм.
2. **Проприетарные блобы** (модем, DSP, драйверы от Qualcomm/Oppo) берутся из
   стоковой прошивки — они не открыты. Без них система не заведётся.
3. **Стадия порта [WIP]** — мета-слой Beluga помечен как work-in-progress.
   Экран, сенсор и базовая система работают, но не всё железо гарантированно
   поддерживается.
4. Прошивка/файлы стока — собственность OPPO/Qualcomm; распространять их
   здесь мы не будем, только ссылки и методы.

---

## Полезные ссылки

| Что | Ссылка |
|---|---|
| Ядро (GitHub) | https://github.com/Mashopy/android_kernel_oppo_msm8909w |
| Мета-слой Beluga (AsteroidOS) | https://github.com/MagneFire/meta-beluga-hybris |
| Манифест Android для пересборки | https://github.com/MagneFire/android_manifest |
| Сборка AsteroidOS | https://asteroidos.org/wiki/documentation/ |
| Общий device config msm8909w | https://github.com/MagneFire/android_device_asteroid_g8909w |

---

## Статус

- [x] Ядро найдено и подтверждено (Beluga, msm8909w)
- [x] Конфиг ядра и device tree в наличии
- [x] Мета-слой AsteroidOS для beluga существует
- [ ] Полная сборка на машине (требует OpenEmbedded + время)
- [ ] Загрузка на живом устройстве (требует сам девайс + fastboot)
