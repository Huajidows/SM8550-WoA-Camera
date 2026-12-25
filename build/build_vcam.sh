#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT_DIR="${OUT_DIR:-$ROOT_DIR/out}"
mkdir -p "$OUT_DIR"

MINGW_CXX="${MINGW_CXX:-aarch64-w64-mingw32-clang++}"
OSSL="${OSSL:-$(command -v osslsigncode || true)}"
SIGN_CERT="${SIGN_CERT:-}"
SIGN_KEY="${SIGN_KEY:-}"

echo "  CXX K60CamSource.dll"
"$MINGW_CXX" -std=c++17 -O3 -shared -Wall -Wextra -Wno-unused-parameter -Wno-microsoft-exception-spec \
  -D_WIN32_WINNT=0x0A00 -DWINVER=0x0A00 -DNTDDI_VERSION=0x0A00000B \
  -I"$ROOT_DIR/src" "$ROOT_DIR/src/K60CamSource.cpp" "$ROOT_DIR/src/K60CamSource.def" \
  -static-libgcc -static-libstdc++ -Wl,-Bstatic -lwinpthread -Wl,-Bdynamic \
  -lmfplat -lmfuuid -lole32 -ladvapi32 -luuid \
  -o "$OUT_DIR/K60CamSource_unsigned.dll"

if [[ -n "$SIGN_CERT" && -n "$SIGN_KEY" && -n "$OSSL" ]]; then
  rm -f "$OUT_DIR/K60CamSource.dll"
  "$OSSL" sign -certs "$SIGN_CERT" -key "$SIGN_KEY" \
    -h sha256 -n "Redmi K60 Pro Native Virtual Camera Source" \
    -in "$OUT_DIR/K60CamSource_unsigned.dll" -out "$OUT_DIR/K60CamSource.dll"
else
  cp "$OUT_DIR/K60CamSource_unsigned.dll" "$OUT_DIR/K60CamSource.dll"
  echo "  [NOTE] SIGN_CERT/SIGN_KEY not provided; produced unsigned K60CamSource.dll"
fi

echo "  CXX k60cam_reg.exe"
"$MINGW_CXX" -std=c++17 -O2 -Wall -Wextra -Wno-unused-parameter \
  -D_WIN32_WINNT=0x0A00 -DWINVER=0x0A00 -DNTDDI_VERSION=0x0A00000B \
  -I"$ROOT_DIR/src" "$ROOT_DIR/src/k60cam_reg.cpp" \
  -static-libgcc -static-libstdc++ \
  -lmfplat -lmf -lmfreadwrite -lmfuuid -lole32 -ladvapi32 -luuid -luser32 -lgdi32 \
  -o "$OUT_DIR/k60cam_reg.exe"

python3 - "$OUT_DIR/K60CamSource.dll" "$OUT_DIR/k60cam_reg.exe" << 'PY'
import sys, struct, hashlib
for p in sys.argv[1:]:
    d = open(p, "rb").read()
    pe = struct.unpack_from("<I", d, 0x3c)[0]
    mach = struct.unpack_from("<H", d, pe+4)[0]
    print(f"[OK] {p}: {len(d):,} B | mach=0x{mach:04x} | sha256={hashlib.sha256(d).hexdigest()[:16]}")
    assert mach == 0xaa64
PY
