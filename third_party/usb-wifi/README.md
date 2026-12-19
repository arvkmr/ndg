# Gen5W USB Wi-Fi modules

The full NDG package ships x86-64 modules for Linux `4.1.27-abl`.
The [manifest](../../tooling/modules/usb-wifi/etc/SHA256SUMS) pins every
module, the USB profile table and the RT5572 firmware. The builder checks
the entire set. The loader verifies the table and selected files before
inserting any module.

| Module | Source |
|---|---|
| 8821au | [morrownr 8821au-20210708](https://github.com/morrownr/8821au-20210708/tree/1a819991f5b75e64dfcf922b96a6681f367cbba0) |
| 88x2bu | [morrownr 88x2bu-20210702](https://github.com/morrownr/88x2bu-20210702/tree/418d71cc00cd18b4a671f8c49ecce9b19cbfd3c9) |
| 8851bu | [miftahfaridhh rtl8851bu](https://github.com/miftahfaridhh/rtl8851bu/tree/de6d926fecd74a49a772eac90bb737e87af8e917) |
| rt2800usb and support modules | [Linux 4.1.27](https://cdn.kernel.org/pub/linux/kernel/v4.x/linux-4.1.27.tar.xz) |

See the Realtek notices for [8821au](LICENSE.8821au), [88x2bu](LICENSE)
and [8851bu](LICENSE.8851bu) and the [GPL text](../../tooling/licenses/GPL-2.0.txt).
RT5572 additionally uses unmodified [rt2870.bin](https://gitlab.com/kernel-firmware/linux-firmware/-/blob/20250613/rt2870.bin)
under the [Ralink firmware terms](../../tooling/licenses/LICENCE.ralink-firmware.txt).

## Rebuilding

NDG uses the prebuilt files. To reproduce them separately, run from this
directory on Linux with Docker, curl, sha256sum and Python 3. The CI artifact
`usb-wifi-gpl-source` includes the source archives in `input/` and this recipe.
Skip the fetch step if using that bundle.

```sh
mkdir -p out
sh fetch.sh out/input
docker build -t ndg-usb-wifi - < Dockerfile
docker run --rm --network none \
  -v "$PWD/out/input:/input:ro" -v "$PWD:/recipe:ro" -v "$PWD/out:/out" \
  ndg-usb-wifi sh /recipe/build.sh
for f in out/*.raw.ko; do
    python3 compat.py "$f" "${f%.raw.ko}.ko"
done
```

For the CI source bundle substitute `$PWD/input` for `$PWD/out/input`.
Compare the printed digests with the manifest. The reference build used
Ubuntu 22.04, GCC 11.4.0 and GNU ld 2.38. The 8851bu source embeds the build
time, so the recipe fixes it to the original build.

`upstream.config` is the Linux 4.1.27 configuration used for EU 260128.
`build.sh` adjusts the kernel header for the observed module layout,
adapts one 8821au interface-name copy for Linux 4.1 and allocates COMMON
symbols. `compat.py` converts x86-64 PLT32 relocations to PC32 for the older
loader and checks the module layout. Only the final files belong on the stick.
