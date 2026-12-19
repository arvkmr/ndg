#!/bin/sh
# Download unmodified upstream sources for rebuilding or distributing the T3U driver.
set -eu
mkdir -p "$1"
cd "$1"
curl -fLsS --retry 3 https://codeload.github.com/morrownr/88x2bu-20210702/tar.gz/418d71cc00cd18b4a671f8c49ecce9b19cbfd3c9 -o 88x2bu.tar.gz
curl -fLsS --retry 3 https://cdn.kernel.org/pub/linux/kernel/v4.x/linux-4.1.27.tar.xz -o linux-4.1.27.tar.xz
echo 'cffc015ecf064fa3f71c9d206597671eaf3d2f6b6a8911f78eacea4ea476128b  88x2bu.tar.gz' | sha256sum -c -
echo 'bbcee06be527730439f9db48f64fa626a5bde3aae69284958191972087adf309  linux-4.1.27.tar.xz' | sha256sum -c -
