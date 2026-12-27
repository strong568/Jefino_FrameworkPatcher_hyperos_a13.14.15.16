# Kaorios Toolbox 2.0.6.4 Integration

This repository supports **both** legacy **Kaorios Toolbox 1.0.9** (default for backward compatibility) and the latest **Kaorios Toolbox 2.0.6.4** powered by [`hzzmonetvn/Kaorios-Patcher`](https://github.com/hzzmonetvn/Kaorios-Patcher) and [`hzzmonetvn/Kaorios-Toolbox`](https://github.com/hzzmonetvn/Kaorios-Toolbox).

## Comparison: 1.0.9 vs 2.0.6.4

| Feature | 1.0.9 (Legacy) | 2.0.6.4 (Latest) |
| :--- | :--- | :--- |
| Required JARs | `framework.jar` | `framework.jar` + `services.jar` |
| Hook Package | `com.android.internal.util.kaorios` | `android.security.kaorios.KaoriosHook` |
| KeyMint / StrongBox / Leaf Attestation | Basic KeyStore2 hook | Full `KeyStoreSecurityLevel` + `KeyStore2` + `AndroidKeyStoreKeyPairGeneratorSpi` + `AndroidKeyStoreSpi` |
| Native PIF & Hardware Spoofing | No | 4-ABI `libkaoripif.so` (`arm64-v8a`, `armeabi-v7a`, `x86_64`, `x86`, 16 KB page-aligned) |
| SystemServer + Advanced Policy (HMA / HideDev / SpoofInstaller) | No | Yes (`SystemServer.run()` + `sepolicy.rule` + `ComputerEngine` / `AppsFilterBase` / `NameValueCache` / `AccessibilityManagerService`) |
| Pre-flash Verification | None | Automatic `kaorios-patcher verify` |
| Module `system.prop` | Sets legacy `persist.sys.kaorios=kousei` | Clean (no deprecated props; boot-completed `service.sh` + `action.sh` + no-op `post-fs-data.sh`) |

## Usage

### GitHub Actions (`android13.yml` – `android16.yml`)
1. Include `kaorios_toolbox` in `features` and choose `kaorios_version: 2.0.6.4` (or put `kaorios_toolbox_2064` directly in `features`).
2. Provide **both** `framework_url` and `services_url`.
3. Optionally select `kaorios_apk_variant` (`miuix`, `standard`, or `none`).

### Command Line
```bash
# Kaorios Toolbox 2.0.6.4 (with Signature Verification Bypass)
./scripts/patcher_a16.sh 36 munch OS2.0.100 \
  --framework --services --miui-services \
  --disable-signature-verification \
  --kaorios-toolbox-2064 \
  --kaorios-apk-variant miuix

# Or using --kaorios-version
./scripts/patcher_a15.sh 35 munch OS2.0.100 \
  --framework --services \
  --kaorios-toolbox --kaorios-version 2.0.6.4
```

### Additional 2.0.6.4 CLI Flags
- `--kaorios-apk-variant <miuix|standard|none>`: Select bundled KaoriosToolbox 2.0.6.4 APK variant (default: `miuix`).
- `--kaorios-no-hide-app`: Skip Hide App List / HMA hooks.
- `--kaorios-no-hide-dev`: Skip Hide Developer Options & Accessibility hooks.
- `--kaorios-no-spoof-installer`: Skip Spoof Installer Source hooks.
- `--kaorios-remove-hooks`: Pre-clean legacy ROM/Kaorios hooks before patching.
- `--kaorios-redivision`: Enable DEX redivision (useful if `framework.jar` hits the 65535 method ceiling).
- `--kaorios-fakegapps`: Also apply standalone FakeGApps signature spoofing for microG.
- `--kaorios-backend <zip>`: Override bundled `classes.dex` and/or 4-ABI `libkaoripif.so` from a custom backend ZIP.

## References
- [Kaorios Toolbox](https://github.com/hzzmonetvn/Kaorios-Toolbox)
- [Kaorios Toolbox Manual Patch Guide (2.0.6.4+)](https://github.com/hzzmonetvn/Kaorios-Toolbox/blob/main/docs/guide/manual.md)
- [Kaorios-Patcher CLI](https://github.com/hzzmonetvn/Kaorios-Patcher)
