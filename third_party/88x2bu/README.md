# Archer T3U v1 driver

NDG ships the prebuilt GPL-2.0-only module in
`tooling/modules/usb-wifi/drivers/88x2bu.ko`. Its SHA-256 is
`659d31b13b6484b4a50255d5eddbffa9f2ecf546abcc35e0550b76e76ffe44cb`.
The [Realtek notice](LICENSE) and [GPL text](../../tooling/licenses/GPL-2.0.txt)
apply to the driver.

The sources are [morrownr 88x2bu-20210702 at 418d71c](https://github.com/morrownr/88x2bu-20210702/tree/418d71cc00cd18b4a671f8c49ecce9b19cbfd3c9)
and [Linux 4.1.27](https://cdn.kernel.org/pub/linux/kernel/v4.x/linux-4.1.27.tar.xz).
The CI artifact `t3u-gpl-source` includes both archives and this recipe.
The NDG build needs neither download. To rebuild the driver separately,
run from this directory on Linux with Docker, curl, sha256sum and Python 3.

```sh
mkdir -p out
sh fetch.sh out/input   # or use the source bundle's input directory
docker build -t ndg-t3u - < Dockerfile
docker run --rm --network none \
  -v "$PWD/out/input:/input:ro" -v "$PWD:/recipe:ro" -v "$PWD/out:/out" \
  ndg-t3u sh /recipe/build.sh
python3 compat.py out/88x2bu.raw.ko out/88x2bu.ko
sha256sum out/88x2bu.ko
```

The reference build used Ubuntu 22.04, GCC 11.4.0 and GNU ld 2.38.
`upstream.config` is the Linux 4.1.27 configuration used for EU 260128.
`build.sh` adjusts the kernel header for the observed module layout and
allocates COMMON symbols. `compat.py` converts x86-64 PLT32 relocations
to PC32 for the older loader and checks the module layout. Only the final
file matches the card. Compiler changes may affect the digest. The public
file check and the loader both pin the verified build.
