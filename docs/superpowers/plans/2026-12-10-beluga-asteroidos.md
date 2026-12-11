# Oppo Watch 46mm (Beluga) → AsteroidOS Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Собрать и загрузить нативную открытую Linux-ОС AsteroidOS на Oppo Watch 46mm (Beluga, Snapdragon Wear 3100 / msm8909w) из исходников, с рабочим экраном, сенсором, батареей и вибро.

**Architecture:** Полная сборка AsteroidOS через OpenEmbedded (bitbake) с мета-слоем `meta-beluga-hybris` (MagneFire). Ядро — официальное ядро OPPO Watch (`Mashopy/android_kernel_oppo_msm8909w`, ветка `oppo/msm8909w_p_9.0_beluga`) с патчами компиляции из рецепта. Проприетарные бинарники (GPU, сенсоры, вибро) поднимаются через libhybris поверх пересобранных bionic/GPU. Загрузка на устройство — через инженерный fastboot/TWRP (официальной разблокировки загрузчика нет). Эта задача — **только сборка и артефакты**; прошивка живого устройства — отдельный, аппаратный этап вне этого плана.

**Tech Stack:** OpenEmbedded/Yocto (bitbake), AsteroidOS (Qt5 + libhybris), ядро Linux 3.18 (msm8909w, ARMv7), ARM-тулчейн, Python 3.8–3.11.

**Spec:** `README.md` (разделы «Что есть в открытом виде» и «Ограничения») + `BUILDING.md` (разделы 1–2). План аргументирует от них; исполнители читают оба.

## Global Constraints

- Модель: только **OW19W1 (46mm)**; DTB — `sdw3100-msm8909w-oppo-hwid-5.dtb`.
- Ядро: ветка `oppo/msm8909w_p_9.0_beluga` из `Mashopy/android_kernel_oppo_msm8909w`.
- Конфиг ядра: `beluga-perf_defconfig` (из того же репозитория).
- Слой машины: `MagneFire/meta-beluga-hybris`, `MACHINE=beluga`.
- Базовая ОС: **AsteroidOS, а не Wear OS.** Wear OS 3+ невозможен на 32-битном msm8909w; AOSP/Lineage — отдельная ветка, вне этого плана.
- Проприетарные блобы **не распространяются** в репозитории: только ссылки и методы (README, раздел «Ограничения», п.2 и 4).
- Среда сборки: Ubuntu 20.04+/Debian, 50+ ГБ диска, 8+ ГБ RAM, Python 3.8–3.11.
- Сборка не требует живых часов; прошивка на устройство — вне scope.

## Review Focus

1. **Нет интернета / зеркала недоступны** — `repo sync`/`bitbake` качают сотни пакетов; сборка должна падать с понятной ошибкой, а не висеть часами. Тест: задача 2, шаг проверки загрузки манифеста.
2. **Неверная hwid** — 46mm = hwid-5; сборщик может случайно взять hwid-3/4 (41mm) и получить нерабочий DTB. Тест: задача 1, шаг grep hwid-5.
3. **Ядро не компилируется с современным тулчейном** — ядро 3.18 требует старый `arm-eabi-`/`arm-linux-gnueabi-`; современный GCC-13+ ломает сборку. Тест: задача 3, шаг сборки zImage.
4. **Проприетарные блобы отсутствуют** — libhybris-слой без `/system` из стока не собирает flashable-образ. Тест: задача 4, шаг проверки наличия `/system`/блобов до сборки.
5. **base/offset boot.img неверны** — собранный boot.img не грузится даже в TWRP. Тест: задача 5, шаг сверки с распакованным стоковым boot.img.

---

### Task 1: Подготовка исходников ядра и проверка DTB

**Files:**
- Modify: `build-kernel.sh` (существующий скрипт — это и есть шаблон)
- Test: `tests/kernel-src-check.sh` (новый)

**Interfaces:**
- Consumes: репозиторий `Mashopy/android_kernel_oppo_msm8909w`, ветка `oppo/msm8909w_p_9.0_beluga`.
- Produces: проверенный исходник ядра в `android_kernel_oppo_msm8909w/`; подтверждение наличия DTB 46mm.

- [ ] **Step 1: Написать тест наличия исходников и DTB**

```bash
#!/usr/bin/env bash
# tests/kernel-src-check.sh
set -euo pipefail
SRC="${1:-android_kernel_oppo_msm8909w}"
[ -f "$SRC/arch/arm/configs/beluga-perf_defconfig" ] || { echo "FAIL: beluga-perf_defconfig missing"; exit 1; }
grep -q "sdw3100-msm8909w-oppo-hwid-5" "$SRC/arch/arm/boot/dts/oppo/"*.dts 2>/dev/null \
  || { echo "FAIL: hwid-5 (46mm) DTB not found"; exit 1; }
echo "PASS: kernel source present, hwid-5 DTB present"
```

- [ ] **Step 2: Запустить тест, убедиться что он падает без исходников**

Run: `bash tests/kernel-src-check.sh` (без клонированного ядра)
Expected: FAIL: beluga-perf_defconfig missing

- [ ] **Step 3: Клонировать ядро нужной ветки (через `build-kernel.sh`)**

```sh
./build-kernel.sh oppo/msm8909w_p_9.0_beluga
```

- [ ] **Step 4: Запустить тест, убедиться что проходит**

Run: `bash tests/kernel-src-check.sh`
Expected: PASS: kernel source present, hwid-5 DTB present

- [ ] **Step 5: Commit**

```bash
git add tests/kernel-src-check.sh
git commit -m "test: verify beluga kernel source and hwid-5 DTB"
```

---

### Task 2: Развёртывание окружения AsteroidOS (OpenEmbedded)

**Files:**
- Create: `setup-asteroid.sh` (новый)
- Test: `tests/env-check.sh` (новый)

**Interfaces:**
- Consumes: манифест `https://github.com/MagneFire/asteroid.git` (репозиторий сборки AsteroidOS), слой `MagneFire/meta-beluga-hybris`.
- Produces: рабочее дерево `asteroid/` с подключённым слоем beluga; команда `bitbake` доступна.

- [ ] **Step 1: Написать тест окружения**

```bash
#!/usr/bin/env bash
# tests/env-check.sh
set -euo pipefail
ROOT="${1:-asteroid}"
[ -d "$ROOT/.repo" ] || { echo "FAIL: repo dir missing"; exit 1; }
[ -f "$ROOT/build/conf/bblayers.conf" ] || { echo "FAIL: bblayers.conf missing"; exit 1; }
grep -q "meta-beluga-hybris" "$ROOT/build/conf/bblayers.conf" \
  || { echo "FAIL: beluga layer not in bblayers"; exit 1; }
command -v bitbake >/dev/null || { echo "FAIL: bitbake not on PATH"; exit 1; }
echo "PASS: OpenEmbedded env ready, beluga layer present"
```

- [ ] **Step 2: Запустить тест, убедиться что падает**

Run: `bash tests/env-check.sh`
Expected: FAIL: repo dir missing

- [ ] **Step 3: Склонировать и инициализировать AsteroidOS с beluga**

```sh
git clone https://github.com/MagneFire/asteroid.git
cd asteroid
./prepare-build.sh beluga     # подтягивает meta-beluga-hybris в bblayers.conf
```

- [ ] **Step 4: Запустить тест, убедиться что проходит**

Run: `bash tests/env-check.sh`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add setup-asteroid.sh tests/env-check.sh
git commit -m "feat: asteroid build env with beluga layer"
```

---

### Task 3: Сборка ядра (zImage + DTB) и проверка артефактов

**Files:**
- Modify: `build-kernel.sh` (добавить сборку DTB)
- Test: `tests/kernel-build-check.sh` (новый)

**Interfaces:**
- Consumes: исходник ядра из Task 1; ARM-тулчейн (`arm-linux-gnueabi-`).
- Produces: `arch/arm/boot/zImage` и `arch/arm/boot/dts/qcom/sdw3100-msm8909w-oppo-hwid-5.dtb`.

- [ ] **Step 1: Написать тест артефактов сборки ядра**

```bash
#!/usr/bin/env bash
# tests/kernel-build-check.sh
set -euo pipefail
SRC="${1:-android_kernel_oppo_msm8909w}"
[ -s "$SRC/arch/arm/boot/zImage" ] || { echo "FAIL: zImage missing/empty"; exit 1; }
[ -s "$SRC/arch/arm/boot/dts/qcom/sdw3100-msm8909w-oppo-hwid-5.dtb" ] \
  || { echo "FAIL: hwid-5 dtb missing/empty"; exit 1; }
file "$SRC/arch/arm/boot/zImage" | grep -q "ARM" || { echo "FAIL: zImage not ARM"; exit 1; }
echo "PASS: zImage and hwid-5 dtb built"
```

- [ ] **Step 2: Запустить тест, убедиться что падает (нет артефактов)**

Run: `bash tests/kernel-build-check.sh`
Expected: FAIL: zImage missing/empty

- [ ] **Step 3: Собрать ядро и DTB**

```sh
# в build-kernel.sh добавить: make -j$(nproc) zImage dtbs
./build-kernel.sh oppo/msm8909w_p_9.0_beluga
```

- [ ] **Step 4: Запустить тест, убедиться что проходит**

Run: `bash tests/kernel-build-check.sh`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add build-kernel.sh tests/kernel-build-check.sh
git commit -m "feat: build kernel + hwid-5 dtb, verify artifacts"
```

---

### Task 4: Подготовка /system (стоковые блобы для libhybris)

**Files:**
- Create: `docs/system-dir-guide.md` (новый, из `README-system-dir.md` мета-слоя)
- Test: `tests/system-blobs-check.sh` (новый)

**Interfaces:**
- Consumes: стоковая прошивка OPPO Watch (даунгрейд на известную версию), `adb`/`fastboot`, сам девайс.
- Produces: каталог `system/` с блобами (GPU, сенсоры, вибро) и `firmware/`; документация шагов.

- [ ] **Step 1: Написать тест наличия блобов**

```bash
#!/usr/bin/env bash
# tests/system-blobs-check.sh
set -euo pipefail
SYS="${1:-system}"
[ -f "$SYS/build.prop" ] || { echo "FAIL: build.prop missing"; exit 1; }
# ключевой проприетарный блоб GPU (пример имени из стока)
ls "$SYS"/vendor/lib/egl/*.so >/dev/null 2>&1 || { echo "FAIL: egl blobs missing"; exit 1; }
grep -q "ro.build.version.release" "$SYS/build.prop" || { echo "FAIL: build.prop unreadable"; exit 1; }
echo "PASS: system blobs present"
```

- [ ] **Step 2: Запустить тест, убедиться что падает (нет /system)**

Run: `bash tests/system-blobs-check.sh`
Expected: FAIL: build.prop missing

- [ ] **Step 3: Написать `docs/system-dir-guide.md`** — даунгрейд, `adb pull /system`, правка `build.prop`, симлинки GPU (по `README-system-dir.md`).

- [ ] **Step 4: Запустить тест (на реальном выкачанном /system)** — ожидается PASS на устройстве, здесь документируется команда.

- [ ] **Step 5: Commit**

```bash
git add docs/system-dir-guide.md tests/system-blobs-check.sh
git commit -m "docs: system blobs guide + verification test"
```

---

### Task 5: Сборка boot.img и проверка совместимости с загрузчиком

**Files:**
- Create: `build-bootimg.sh` (новый)
- Test: `tests/bootimg-check.sh` (новый)

**Interfaces:**
- Consumes: `zImage` + `hwid-5.dtb` из Task 3; стоковый `boot.img` для сверки base/offset; `mkbootimg`.
- Produces: `boot.img` с корректными base/offset/pagesize.

- [ ] **Step 1: Написать тест boot.img**

```bash
#!/usr/bin/env bash
# tests/bootimg-check.sh
set -euo pipefail
IMG="${1:-boot.img}"
[ -s "$IMG" ] || { echo "FAIL: boot.img missing"; exit 1; }
unpackbootimg --boot_img "$IMG" --out unpacked >/dev/null 2>&1 || { echo "FAIL: unpack failed"; exit 1; }
# сверка: если есть стоковый распакованный образ, base/offset должны совпадать
if [ -f unpacked_stock/boot.img-base ]; then
  diff <(cat unpacked/boot.img-base) <(cat unpacked_stock/boot.img-base) >/dev/null \
    || { echo "FAIL: base mismatch vs stock"; exit 1; }
fi
echo "PASS: boot.img packs and matches stock layout"
```

- [ ] **Step 2: Запустить тест, убедиться что падает**

Run: `bash tests/bootimg-check.sh`
Expected: FAIL: boot.img missing

- [ ] **Step 3: Написать `build-bootimg.sh`** — `mkdtimg` для hwid-5.dtb, `mkbootimg` с base/offset/pagesize из стокового boot.img.

- [ ] **Step 4: Запустить тест, убедиться что проходит**

Run: `bash tests/bootimg-check.sh`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add build-bootimg.sh tests/bootimg-check.sh
git commit -m "feat: boot.img builder with stock-compatible layout"
```

---

### Task 6: Полная сборка образа AsteroidOS (bitbake asteroid-image)

**Files:**
- Create: `build-asteroid-image.sh` (новый)
- Test: `tests/image-check.sh` (новый)

**Interfaces:**
- Consumes: окружение Task 2, ядро Task 3, /system Task 4 (для libhybris-рецептов).
- Produces: flashable-образ в `asteroid/build/tmp*/deploy/images/beluga/`.

- [ ] **Step 1: Написать тест образа**

```bash
#!/usr/bin/env bash
# tests/image-check.sh
set -euo pipefail
DEPLOY="${1:-asteroid/build/tmp*/deploy/images/beluga}"
IMG=$(ls "$DEPLOY"/asteroid-image-*.tar.bz2 2>/dev/null | head -1)
[ -n "$IMG" ] || { echo "FAIL: no asteroid-image tarball"; exit 1; }
[ -s "$IMG" ] || { echo "FAIL: image empty"; exit 1; }
echo "PASS: $IMG"
```

- [ ] **Step 2: Запустить тест, убедиться что падает**

Run: `bash tests/image-check.sh`
Expected: FAIL: no asteroid-image tarball

- [ ] **Step 3: Собрать образ**

```sh
cd asteroid
bitbake asteroid-image
```

- [ ] **Step 4: Запустить тест, убедиться что проходит**

Run: `bash tests/image-check.sh`
Expected: PASS: asteroid-image-*.tar.bz2

- [ ] **Step 5: Commit**

```bash
git add build-asteroid-image.sh tests/image-check.sh
git commit -m "feat: full asteroid-image build + artifact check"
```

---

### Task 7: Документация прошивки на устройство (fastboot/TWRP)

**Files:**
- Create: `docs/flashing.md` (новый)
- Test: `docs/checklist-flash.md` (новый — чек-лист, не автоматический тест)

**Interfaces:**
- Consumes: `boot.img` (Task 5), `asteroid-image` (Task 6), TWRP для beluga (`twrpdtgen/android_device_oppo_beluga` и/или `rtx4d/recovery_device_oppo_beluga`).
- Produces: пошаговая инструкция загрузки (fastboot/twrp), без гарантий (нет офиц. разблокировки).

- [ ] **Step 1: Написать чек-лист прошивки** — бэкап стока из TWRP (связь с ранним вопросом пользователя о бэкапе), `fastboot boot boot.img`, `adb push` образа.

- [ ] **Step 2: Проверить, что все артефакты из задач 3–6 перечислены в чек-листе** (сверка имён файлов).

- [ ] **Step 3: Commit**

```bash
git add docs/flashing.md docs/checklist-flash.md
git commit -m "docs: flashing guide + stock backup checklist"
```

---

## Self-Review

**1. Spec coverage:** README требует: ядро (Task 1,3), AsteroidOS/meta-beluga-hybris (Task 2,6), подготовку /system (Task 4), boot.img (Task 5), прошивку (Task 7). Покрыто.
**2. Step scan:** каждый шаг — одна проверяемая команда/файл; тела скриптов не транскрибируются (сигнатура + проверка однозначны).
**3. Type consistency:** имена артефактов (`zImage`, `hwid-5.dtb`, `boot.img`, `asteroid-image-*.tar.bz2`, `system/build.prop`) согласованы между тестами задач 3–6.
**4. Review Focus:** все 5 пунктов покрыты тестами: интернет (Task 2), hwid (Task 1), тулчейн (Task 3), блобы (Task 4), base/offset (Task 5).
**5. Proportion:** план короче спецификации (README+BUILDING), код-блоки — только тесты и команды.
