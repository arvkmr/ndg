#!/bin/sh
# Run in a disposable Ubuntu 22.04 build container, with the sources mounted in /input.
set -eu
cd /tmp
echo 'bbcee06be527730439f9db48f64fa626a5bde3aae69284958191972087adf309  /input/linux-4.1.27.tar.xz' | sha256sum -c -
echo 'cffc015ecf064fa3f71c9d206597671eaf3d2f6b6a8911f78eacea4ea476128b  /input/88x2bu.tar.gz' | sha256sum -c -
tar xf /input/linux-4.1.27.tar.xz
mkdir 88x2bu
tar xf /input/88x2bu.tar.gz --strip-components=1 -C 88x2bu
cd linux-4.1.27
export ARCH=x86_64 CROSS_COMPILE=x86_64-linux-gnu-
kbuild() { make -s CC="x86_64-linux-gnu-gcc -fno-pie" "$@"; }
export KCFLAGS="-fno-pie -fcommon -Wno-pointer-sign -Wno-attributes -Wno-address-of-packed-member"
export HOSTCFLAGS="-O2 -fcommon"
# Match 4.1.27-abl struct module (504 bytes, init at 304 and exit at 488).
sed -i '/^[[:space:]]*int (\*init)(void);/i\    unsigned long ev6_lab_reserved;' include/linux/module.h
cp /recipe/upstream.config .config
kbuild olddefconfig
kbuild -j4 modules_prepare
kbuild -j4 M=/tmp/88x2bu TopDIR=/tmp/88x2bu CONFIG_RTL8822BU=m CONFIG_PLATFORM_I386_PC=y CONFIG_PLATFORM_AUTODETECT=n \
    CONFIG_PLATFORM_ARM64_JETSON=n CONFIG_MP_INCLUDED=n CONFIG_WIFI_MONITOR=n CONFIG_POWER_SAVE=n \
    CONFIG_PROC_DEBUG=n CONFIG_RTW_DEBUG=n CONFIG_AP_MODE=y modules
# The older loader needs COMMON symbols allocated in .bss.
x86_64-linux-gnu-ld -r -d /tmp/88x2bu/88x2bu.ko -o /out/88x2bu.raw.ko
