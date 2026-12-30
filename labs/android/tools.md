# Android tools on the Mac

All commands run from the waves worktree. Use `source labs/android/env.sh` for this shell. The file selects existing tools by path and does not change the login environment.

| Item | Local location | Installation |
| --- | --- | --- |
| arm64 Temurin JDK 17.0.15 | `/Library/Java/JavaVirtualMachines/temurin-17.jdk/Contents/Home` | Already installed, selected with `/usr/libexec/java_home -v17` |
| Flutter 3.50.4, Dart 3.14.4 | `~/Library/Android/fantasy/flutter` | APFS copy of the pinned SDK at revision fd84ba6db8. Only the copy received `flutter precache --android` |
| Android command-line tools 19.0 | `~/Library/Android/sdk/cmdline-tools/latest` | New. Google archive `commandlinetools-mac-13114758_latest.zip`, SHA-256 `5673201e6f3869f418eeed3b5cb6c4be7401502bd0aae1b12a29d164d647a54e` |
| Host CMake 3.31.6 and Ninja 1.11.1.4 | `~/Library/Android/fantasy/venv` | New private Python environment |
| Host glslc 2026.4 and Vulkan headers/loader | `/opt/homebrew` | Already installed |

The Android SDK packages are requested explicitly, so this does not update existing packages. The installer needs Michael to review the Android SDK license before it can install them. Do not pipe answers into it.

```sh
source labs/android/env.sh
sdkmanager 'platform-tools' 'platforms;android-36' 'build-tools;36.0.0' \
  'ndk;28.2.13676358' 'cmake;3.22.1' 'emulator' 'system-images;android-36;default;arm64-v8a'
```

Generated products, local.properties, caches, the AVD and captures stay off the feature branch. No Homebrew upgrades, Flutter configuration changes, Xcode changes or account setup. Emulator and simulator evidence covers pictures and logic. Only a physical Android device can establish frame rate.

For the development pass, `~/Library/Android/fantasy/deps/MoltenVK` contains the new macOS-only 1.4.2 runtime from Khronos. The archive SHA-256 is `f95765a6229cb7b915990a2890ce12ebe36a730b021545d3d52ae69ce4c4024e`. The existing Vulkan loader finds it through a process-local `VK_DRIVER_FILES`. The private venv also has clang-format 20.1.8. CMake pins the public source archives of lzfse, astcenc, stb_image and nlohmann/json by digest. The same archives are cached in the private deps folder for host builds. Gradle 9.5.0 downloaded to the new Gradle user cache via the Flutter template wrapper.

`labs/android/build-study.sh` uses a separate project copy under `~/Library/Android/fantasy/study-ios` or `study-android`. The test main and fixture files do not ship in the ordinary build. The iOS reference device for this lane is the existing iPhone 17 simulator. Do not use the other lanes' simulators.
