# SM8550-WoA-Camera

**English** | [简体中文](README.zh-CN.md)

> Open-source **native Windows 11 ARM64 quad-camera driver & Media Foundation Virtual Camera** for **Qualcomm Snapdragon 8 Gen 2 (SM8550 / Titan 780 CAMSS)**, built and hardware-verified on **Redmi K60 Pro (`socrates`)**.
>
> Architecture: **Minimal Kernel WDM HAL (`K60CamHal.sys`) → Multi-Threaded Soft-ISP v2 + Auto-HDR LTM + 3A/CDAF (`K60CamSource.dll`) → Windows 11 Native `FrameServer` Dual-Pin Virtual Cameras (Preview/Video + High-Res ZSL Still Capture)**.

[![SoC](https://img.shields.io/badge/SoC-SM8550%20%2F%20Titan%20780%20CAMSS-red)]()
[![OS](https://img.shields.io/badge/OS-Windows%2011%20ARM64-blue)]()
[![Cameras](https://img.shields.io/badge/Cameras-4%2F4%20Native%2030%20FPS%20%2B%2012.6MP%20Still-brightgreen)]()
[![License](https://img.shields.io/badge/License-BSD--2--Clause--Patent-orange)]()

---

## Hardware-Verified Capabilities (Redmi K60 Pro / SM8550)

| # | Windows Camera Name | Physical Sensor | Raw Sensor / PHY Link | Video / Preview (NV12) | Dedicated Still Pin (`PINNAME_IMAGE`) | Verified FPS | Hardware Control |
| :---: | :--- | :--- | :--- | :--- | :--- | :---: | :--- |
| 0 | `Redmi K60 Pro Rear Main (IMX800)` | Sony IMX800 (50MP→12.6MP binned) | `4096×3072` RAW10, 3-Trio 3.0 Gsps C-PHY (`CSIPHY5`), `CCI0 m0 @0x10` | `720×1280` / `1080×1920` / `768×1024` | **`3072×4096` (12.6MP 4:3)** / `2304×4096` (9.4MP 16:9) | **30.15 FPS** (720p)<br>**30.07 FPS** (1080p) | AE / AWB / LTM + **DW9825A VCM CDAF** + **PM8550 Flash/Torch** |
| 1 | `Redmi K60 Pro Front (OV16A1Q)` | OmniVision OV16A1Q (16MP) | `2304×1728` RAW10, 4-lane D-PHY (`CSIPHY4`), `CCI2 m0 @0x10` | `1280×720` / `1920×1080` / `1024×768` | **`2304×1728` (4.0MP 4:3)** / `2304×1296` (3.0MP 16:9) | **30.75 FPS** (720p)<br>**30.09 FPS** (1080p) | AE / AWB / LTM + Face-Tracking ROI |
| 2 | `Redmi K60 Pro Rear Ultra-Wide (OV08D10)` | OmniVision OV08D10 (8MP) | `3264×2448` RAW10, 2-lane D-PHY (`CSIPHY2`), `CCI0 m1 @0x36` | `720×1280` / `1080×1920` / `768×1024` | **`2448×3264` (8.0MP 4:3)** / `1836×3264` (6.0MP 16:9) | **30.06 FPS** | AE / AWB / LTM + **PM8550 Flash/Torch** |
| 3 | `Redmi K60 Pro Rear Macro (OV02B10)` | OmniVision OV02B10 (2MP) | `1600×1200` RAW10, 1-lane D-PHY (`CSIPHY3`), `CCI1 m0 @0x3C` | `720×1280` / `768×1024` | **`1200×1600` (2.0MP 4:3)** / `900×1600` (1.4MP 16:9) | **30.04 FPS** | AE / AWB / LTM + **PM8550 Flash/Torch** |

### Highlights
- **Tear-Free 1080p @ 30 FPS on All Sensors**: 36-bit physical address (`< 64 GB`) hardware triple-buffering (`3 × 15 MB` resident DMA, `slots=3`) pre-allocated at boot (`AUTO_START`), paired with a 4-thread cache-tiled Soft-ISP pipeline.
- **High-Resolution ZSL Still Capture (~0.30 s Shutter)**: Dedicated `PINNAME_IMAGE` stream performs 4-frame ZSL RAW10 multi-frame denoising without restarting the live preview stream.
- **Real-Time Soft-ISP v2 + Auto-HDR LTM + 3A**:
  - 2×2 Bayer supersampling, 3×3 CCM, sRGB tone curve, 2-pass edge-preserving UV denoise;
  - Real-time 24×18 grid local tone mapping (Auto-HDR LTM) with shadow lift;
  - Highlight-protecting hysteresis AE, anti-green-cast AWB with neutral highlight roll-off, and fast anti-hunting CDAF (`0.55–0.82 s`) via DW9825A VCM.
- **10/10 Windows 11 Native Extended Camera Controls**:
  - Full Windows Camera Pro Mode sliders (White Balance, Manual Focus, ISO, Shutter Speed, EV Compensation), Tap-to-Focus / Tap-to-Meter ROI, Face-Tracking ROI, and native **PM8550 SPMI v7 Flash & Video Torch** (kernel-enforced current & hardware safety timer limits: `TORCH <= 300 mA`, `STROBE <= 1000 mA`, safety timer `<= 1000 ms`, auto-off on stream close / driver unload).
- **Cold-Reboot Persistent Orientation**: Writes ACPI `_PLD` (`BACK=90°`, `FRONT=0°`) directly into the Windows `MFCreateVirtualCamera` persistent store so all 4 cameras stay upright across reboots and `FrameServer` reloads.
- **Works Across Standard Apps**: Windows Camera, WeChat, browsers (WebRTC), OBS, Zoom, etc.

---

## Architecture

```text
Windows 11 Camera / WeChat / Browser / OBS
              │
   Windows 11 FrameServer (svchost -k Camera)
              │  (4 System+AllUsers Virtual Cameras, 2 Pins: Video + Still)
    K60CamSource.dll (ARM64 COM MediaSource)
      ├── 4-Thread Cache-Tiled Soft-ISP v2 + 24×18 Auto-HDR LTM
      ├── 4-Frame ZSL RAW10 Still Denoise (~0.30 s shutter)
      └── AE / AWB / CDAF + 10/10 Extended Controls & Async Events
              │  (IOCTL: START / STOP / WAIT_FRAME / SET_CTRL / FLASH_CTRL)
      K60CamHal.sys (Minimal Kernel WDM HAL, AUTO_START)
              │  (MMIO / CCI I2C / SPMI v7 PMIC / CAMCC / CSIPHY / CSID / IFE-Lite0)
   SM8550 Titan 780 CAMSS + 4 Sensors + DW9825A VCM + PM8550 MVFlash
```

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for deep technical details, register/clock notes, hardware errata mitigations, and porting guidance.

---

## Repository Layout

```text
SM8550-WoA-Camera/
├── certs/                        # Public test-signing certificate ONLY (socrates_test.cer, NO private keys)
├── docs/
│   └── ARCHITECTURE.md           # Full hardware architecture, DMA/CCIF/SPMI/_PLD notes
├── src/
│   ├── K60CamHal.c               # Kernel WDM HAL (power/clocks/CCI/3-slot 36-bit DMA/watchdog/VCM/PM8550 flash)
│   ├── k60camhal_ioctl.h         # Shared kernel/user IOCTL ABI
│   ├── k60cam_camss.h            # SM8550 CAMSS / CSIPHY / CSID / IFE-Lite0 / CCI / CAMCC register definitions
│   ├── k60camhal_cli.c           # Standalone HAL diagnostic CLI (status / capture / flash / af-sweep)
│   ├── *_factory_regs.h          # Sensor 19.2 MHz register init sequences (IMX800 / OV16A1Q / OV08D10 / OV02B10)
│   ├── K60CamSource.cpp/.def     # Windows 11 ARM64 COM Virtual Camera MediaSource (Dual-Pin + 10/10 Ext Controls)
│   ├── k60cam_isp.h              # 4-Thread Soft-ISP v2 + Auto-HDR LTM + AE/AWB/CDAF + 4-frame ZSL still pipeline
│   ├── k60cam_mf_defs.h          # MFCreateVirtualCamera / PINNAME_IMAGE / Extended Control ABI definitions
│   └── k60cam_reg.cpp            # Virtual camera registration, persistent _PLD writer, FPS & control verifier
├── build/
│   ├── build_hal.sh              # Cross-compile K60CamHal.sys + k60camhal_cli.exe (clang + lld-link + WDK)
│   └── build_vcam.sh             # Cross-compile K60CamSource.dll + k60cam_reg.exe (llvm-mingw aarch64)
└── tools/
    ├── Install-K60Camera.ps1     # One-click Windows 11 ARM64 installer
    ├── Uninstall-K60Camera.ps1   # Clean uninstaller
    └── Verify-K60Camera.ps1      # Quick health, _PLD, extended controls, and FPS verifier
```

---

## Quick Installation (Windows 11 ARM64)

> ⚠️ **Prerequisites**:
> - Windows 11 ARM64 with Test Signing enabled (`bcdedit /set testsigning on` + reboot once).
> - Compatible SM8550 UEFI with `apps-smmu` camera IFE bypass configuration (e.g., Redmi K60 Pro `socrates` UEFI).
> - This repository contains **open-source code and public test certificate only** — no proprietary Qualcomm blobs, no vendor binaries, and no private keys.

1. Download and extract `SM8550-WoA-Camera-v1.0.0-arm64.zip` from [GitHub Releases](https://github.com/Huajidows/SM8550-WoA-Camera/releases).
2. Open an **Administrator PowerShell** in the extracted folder and run:
   ```powershell
   Set-ExecutionPolicy Bypass -Scope Process -Force
   .\Install-K60Camera.ps1
   ```
   The script imports `socrates_test.cer`, deploys binaries to `C:\K60CamHal\`, registers `K60CamHal` (`AUTO_START`), starts the HAL, and registers all 4 virtual cameras with persistent `_PLD` (`BACK=90°`, `FRONT=0°`).
3. Reboot once so `K60CamHal` pre-allocates its `3 × 15 MB` DMA buffers cleanly at boot (`slots=3`), then open the **Windows Camera** app!

### Verification & Diagnostics
```powershell
.\Verify-K60Camera.ps1            # Check HAL slots=3, 4 virtual cameras, _PLD, 10/10 extended controls
.\Verify-K60Camera.ps1 -Bench1080 # Also run 1080p live FPS benchmark on Rear Main (IMX800)
```
Underlying CLI utilities in `C:\K60CamHal\`:
- `k60camhal_cli.exe status` — verify `slots=3 smmu=0x00000000 drop=0`
- `k60cam_reg.exe ext 0` — verify 10/10 extended controls on Rear Main
- `k60cam_reg.exe test1080 0 90` — 90-frame 1080p capture benchmark (`0`=Main, `1`=Front, `2`=UW, `3`=Macro)
- `k60camhal_cli.exe flash probe` / `torch 150` / `off` — direct PM8550 flash/torch hardware check

### Uninstallation
```powershell
Set-ExecutionPolicy Bypass -Scope Process -Force
.\Uninstall-K60Camera.ps1
```

---

## Building from Source (Linux Cross-Compile)

Requires `clang` (18+), `lld-link`, `llvm-mingw` (`aarch64-w64-mingw32-clang/clang++`), Windows WDK `10.0.26100.0` headers/libs, and optionally `osslsigncode` with your own test-signing cert/key:

```bash
# Build kernel HAL + CLI
WDK_DIR=/path/to/wdk SIGN_CERT=/path/to/cert.pem SIGN_KEY=/path/to/cert.key \
  bash build/build_hal.sh

# Build Media Foundation Virtual Camera DLL + registration utility
MINGW_CXX=/path/to/aarch64-w64-mingw32-clang++ SIGN_CERT=/path/to/cert.pem SIGN_KEY=/path/to/cert.key \
  bash build/build_vcam.sh
```

---

## License

Released under the [BSD-2-Clause-Patent](LICENSE) license.
