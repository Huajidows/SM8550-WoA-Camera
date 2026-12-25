#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT_DIR="${OUT_DIR:-$ROOT_DIR/out}"
mkdir -p "$OUT_DIR"

WDK_DIR="${WDK_DIR:-$HOME/.winsheng_wdk/c}"
WDK_VFS="${WDK_VFS:-$HOME/.winsheng_wdk/wdk_vfs.json}"
WDK_VER="${WDK_VER:-$(ls "$WDK_DIR/Include" | grep '^10\.' | head -n 1)}"
CC="${CC:-$(command -v clang-18 || command -v clang)}"
LLD="${LLD:-$(command -v lld-link-18 || command -v lld-link)}"
OSSL="${OSSL:-$(command -v osslsigncode || true)}"
MINGW_CC="${MINGW_CC:-aarch64-w64-mingw32-clang}"
SIGN_CERT="${SIGN_CERT:-}"
SIGN_KEY="${SIGN_KEY:-}"

COMMON=(
  --target=aarch64-pc-windows-msvc
  -fms-extensions -fms-compatibility -fms-compatibility-version=19.38
  -D_ARM64_=1 -DARM64=1 -D_WIN64=1 -D_KERNEL_MODE=1 -DWINNT=1
  -D_WIN32_WINNT=0x0A00 -DNTDDI_VERSION=0x0A00000F
  -DPOOL_ZERO_DOWN_LEVEL_SUPPORT=1
  -ffreestanding -fno-builtin -fno-stack-protector -mno-stack-arg-probe
  -O2 -Wall -Wextra
  -Wno-unknown-pragmas -Wno-microsoft-anon-tag -Wno-pragma-pack
  -Wno-missing-field-initializers -Wno-unused-parameter -Wno-unused-function
  -Wno-ignored-attributes -Wno-incompatible-pointer-types-discards-qualifiers
  -Wno-sign-compare
  -I"$ROOT_DIR/src"
  -isystem "$WDK_DIR/Include/$WDK_VER/km"
  -isystem "$WDK_DIR/Include/$WDK_VER/shared"
  -isystem "$WDK_DIR/Include/$WDK_VER/km/crt"
)

if [[ -f "$WDK_VFS" ]]; then
  COMMON=(-ivfsoverlay "$WDK_VFS" "${COMMON[@]}")
fi

echo "  CC  K60CamHal.c"
"$CC" "${COMMON[@]}" -c "$ROOT_DIR/src/K60CamHal.c" -o "$OUT_DIR/K60CamHal.obj"

echo "  LD  K60CamHal_unsigned.sys"
"$LLD" /NOLOGO /DRIVER /SUBSYSTEM:NATIVE,10.00 /OSVERSION:10.0 \
  /BASE:0x1C0000000 /DYNAMICBASE /HIGHENTROPYVA /FIXED:NO /NXCOMPAT \
  /TSAWARE:NO /INTEGRITYCHECK /INCREMENTAL:NO /MERGE:.rdata=.text \
  /ENTRY:DriverEntry \
  /OUT:"$OUT_DIR/K60CamHal_unsigned.sys" \
  "$OUT_DIR/K60CamHal.obj" \
  "$WDK_DIR/Lib/$WDK_VER/km/arm64/ntoskrnl.lib" \
  "$WDK_DIR/Lib/$WDK_VER/km/arm64/hal.lib" \
  "$WDK_DIR/Lib/$WDK_VER/km/arm64/libcntpr.lib" \
  "$WDK_DIR/Lib/$WDK_VER/km/arm64/bufferoverflowfastfailk.lib"

if [[ -n "$SIGN_CERT" && -n "$SIGN_KEY" && -n "$OSSL" ]]; then
  rm -f "$OUT_DIR/K60CamHal.sys"
  "$OSSL" sign -certs "$SIGN_CERT" -key "$SIGN_KEY" \
    -h sha256 -n "Redmi K60 Pro Multi-Camera Kernel HAL" \
    -in "$OUT_DIR/K60CamHal_unsigned.sys" -out "$OUT_DIR/K60CamHal.sys"
else
  cp "$OUT_DIR/K60CamHal_unsigned.sys" "$OUT_DIR/K60CamHal.sys"
  echo "  [NOTE] SIGN_CERT/SIGN_KEY not provided; produced unsigned K60CamHal.sys"
fi

echo "  CC  k60camhal_cli.exe"
"$MINGW_CC" -O2 -Wall -I"$ROOT_DIR/src" "$ROOT_DIR/src/k60camhal_cli.c" -o "$OUT_DIR/k60camhal_cli.exe"

python3 - "$OUT_DIR/K60CamHal.sys" "$OUT_DIR/k60camhal_cli.exe" << 'PY'
import sys, struct, hashlib
for p in sys.argv[1:]:
    d = open(p, "rb").read()
    pe = struct.unpack_from("<I", d, 0x3c)[0]
    mach = struct.unpack_from("<H", d, pe+4)[0]
    sub = struct.unpack_from("<H", d, pe+24+68)[0]
    dllc = struct.unpack_from("<H", d, pe+24+70)[0]
    print(f"[OK] {p}: {len(d):,} B | mach=0x{mach:04x} sub={sub} dllc=0x{dllc:04x} | sha256={hashlib.sha256(d).hexdigest()[:16]}")
    assert mach == 0xaa64
PY
