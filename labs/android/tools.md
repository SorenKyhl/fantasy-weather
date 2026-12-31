# Android tools on the Mac

All commands run from the waves worktree. Use `source labs/android/env.sh` for this shell. The file selects existing tools by path and does not change the login environment.

| Item | Local location | Installation |
| --- | --- | --- |
| arm64 Temurin JDK 17.0.15 | `/Library/Java/JavaVirtualMachines/temurin-17.jdk/Contents/Home` | Already installed, selected with `/usr/libexec/java_home -v17` |
| arm64 Temurin JDK 21.0.13.1+2 | `~/Library/Android/fantasy/jdk21/Contents/Home` | New, for Gradle only. Eclipse Adoptium archive `OpenJDK21U-jdk_aarch64_mac_hotspot_21.0.13.1_2.tar.gz` verified against SHA-256 `48067f2b7c958ed104a9d8a5749be7d25220b0a356b4d2d1bcfaab3e16ad0b14` |
| Flutter 3.50.4, Dart 3.14.4 | `~/Library/Android/fantasy/flutter` | APFS copy of the pinned SDK at revision fd84ba6db8. Only the copy received `flutter precache --android` |
| Android command-line tools 19.0 | `~/Library/Android/sdk/cmdline-tools/latest` | New. Google archive `commandlinetools-mac-13114758_latest.zip`, SHA-256 `5673201e6f3869f418eeed3b5cb6c4be7401502bd0aae1b12a29d164d647a54e` |
| Host CMake 3.31.6 and Ninja 1.11.1.4 | `~/Library/Android/fantasy/venv` | New private Python environment |
| Host glslc 2026.4 and Vulkan headers/loader | `/opt/homebrew` | Already installed |
| idb and idb_companion | `~/.local/bin` | Already installed, used with a private local socket to drive the assigned reference simulator |
| Python 3.11.9, NumPy 2.4.2 and Pillow 12.1.1 | `~/.pyenv/versions/3.11.9` | Existing workstation Python for the parity, rig and camera tools |

The Android target compiles for Java 17. With the new Firebase plugins and the Flutter template's Android Gradle plugin 9.3.1, release lint crashed in JavaDocParser on JDK 17 (`java.util.List.removeLast()`). Run Gradle on the isolated JDK 21 by sourcing the environment file. Set `GLOBE_GRADLE_JDK` to another local JDK 21 home if needed. Run one Android build at a time because Flutter's included Gradle build shares its Kotlin compilation cache across apps.

The Android SDK packages are requested explicitly, so this does not update existing packages. Michael accepted the Android SDK license himself on December 30. All remaining installs ran with stdin closed.

| New package | Location relative to `~/Library/Android/sdk` |
| --- | --- |
| Platform tools 37.0.3 including adb | `platform-tools` |
| Android API 36 rev 2 and build tools 36.0.0 | `platforms/android-36`, `build-tools/36.0.0` |
| Android API 35 rev 2, added by Gradle on the first audioplayers build | `platforms/android-35` |
| Android API 34 rev 3, added by Gradle for the shared plugins | `platforms/android-34` |
| NDK r28c, including glslc | `ndk/28.2.13676358` |
| Android CMake 3.22.1 | `cmake/3.22.1` |
| Emulator 37.3.10 | `emulator` |
| AOSP API 36 rev 2 arm64-v8a | `system-images/android-36/default/arm64-v8a` |

```sh
source labs/android/env.sh
sdkmanager 'platform-tools' 'platforms;android-36' 'platforms;android-35' 'platforms;android-34' 'build-tools;36.0.0' \
  'ndk;28.2.13676358' 'cmake;3.22.1' 'emulator' 'system-images;android-36;default;arm64-v8a'
```

Generated products, local.properties, caches, the AVD and captures stay off the feature branch. No Homebrew upgrades, Flutter configuration changes, Xcode changes or account setup. Emulator and simulator evidence covers pictures and logic. Only a physical Android device can establish frame rate.

For the development pass, `~/Library/Android/fantasy/deps/MoltenVK` contains the new macOS-only 1.4.2 runtime from Khronos. The archive SHA-256 is `f95765a6229cb7b915990a2890ce12ebe36a730b021545d3d52ae69ce4c4024e`. The existing Vulkan loader finds it through a process-local `VK_DRIVER_FILES`. The private venv also has clang-format 20.1.8. CMake pins the public source archives of lzfse, astcenc, stb_image and nlohmann/json by digest. The same archives are cached in the private deps folder for host builds. Gradle 9.5.0 downloaded to the new Gradle user cache via the Flutter template wrapper.

`labs/android/build-study.sh` uses a separate project copy under `~/Library/Android/fantasy/study-ios` or `study-android`. The test main and fixture files do not ship in the ordinary build. The iOS reference device for this lane is the existing iPhone 17 simulator. Do not use the other lanes' simulators.

## Dedicated test device

The Snowfall AVD lives under `~/Library/Android/fantasy/avd`. Create it once with `avdmanager create avd --name Snowfall --package 'system-images;android-36;default;arm64-v8a' --device pixel_8`. Its `Snowfall.avd/config.ini` overrides are below.

```ini
hw.lcd.width=1206
hw.lcd.height=2622
hw.lcd.density=480
hw.ramSize=6144M
disk.dataPartition.size=8G
hw.camera.back=none
hw.camera.front=none
hw.audioInput=no
```

`bash labs/android/emulator.sh` starts only this AVD, headless, on port 5562 with Vulkan enabled, host graphics and no snapshots, metrics, microphone or camera. The script records its PID under `$GLOBE_TOOLS/emulator.pid`. Select it explicitly with `adb -s emulator-5562`. Confirm `ro.kernel.qemu`, `wm size`, `wm density`, `pm list features` and `cmd gpu vkjson` before a run. The initial AVD reports Vulkan 1.3 and ASTC LDR. It is a compatibility and visual target. Frame rate needs a physical Android phone.

The additional `SnowfallSmall` AVD uses the same image, Pixel 8 profile and private AVD directory. It has a 1080 × 2400 screen at 480 dpi (360 × 800 logical points), 4096 MB RAM and a 6 GB data partition. Camera and audio input are off. I used it for isolated release route and tracker checks on port 5564 so that the paired run on 5562 could keep its fixed geometry. Its PID was saved separately in `$GLOBE_TOOLS/small-emulator.pid`. The release checks use `--emulator emulator-5564`. The matched image runner still requires the 1206 × 2622 AVD. Neither emulator measures phone frame rate.

The dedicated AVDs have the Android full-screen navigation tutorial suppressed (`immersive_mode_confirmations` set to `confirmed` in the test image). The ordinary sample does not use immersive mode. The matched driver needs the entire framebuffer, so it checks the focused window before each input and stops on an overlay. It never taps a permission prompt. No permission is granted by this setup.

For the 24 dp status bar check, `SnowfallFlat` on port 5566 uses the same image with the Pixel 2 profile at 720 × 1600, 320 dpi, 4096 MB RAM and 4 GB of storage. The three-button bar takes 48 dp. The Pixel 8 profile at the same logical width has a camera cutout and a 44 dp top inset. Both run the same local APK. The headless launch uses the same flags as SnowfallSmall and saves its PID in `$GLOBE_TOOLS/flat-emulator.pid`. The camera and microphone are disabled.

The log reader uses the Android clock just before launch and the new process ID. Android can reuse an ID while the previous run's messages are still in logcat. For an ordinary sample that is already running, the reader uses its elapsed process time. Neither path clears the logs.

## Local reference

Use only the assigned iPhone 17 simulator. For this lane the UUID is `4676E042-A117-4B03-8ABF-8E9F44D53D1E`. The independent reference and Android emulator each have a 1206 × 2622 framebuffer. Check status first. If both the simulator and the private input companion are stopped, run these commands from a shell that stays open.

```sh
source labs/android/env.sh
sim=4676E042-A117-4B03-8ABF-8E9F44D53D1E
xcrun simctl boot "$sim"
xcrun simctl bootstatus "$sim"
idb_companion --udid "$sim" --only simulator --grpc-domain-sock "$GLOBE_TOOLS/idb.sock" \
  --log-level info --terminate-offline 1 > "$GLOBE_TOOLS/idb.log" 2>&1 &
echo $! > "$GLOBE_TOOLS/idb.pid"
```

See [the renderer guide](../../app/docs/android-renderer.md) for building, installing, running the device comparisons and measuring a physical phone. The touch runner uses the companion's Unix socket. No shared simulator or input daemon is needed. When done, shut down only the assigned simulator that this run booted. Verify each saved PID against its command line before stopping your own processes. Keep the comparison gallery separate from the app processes.
