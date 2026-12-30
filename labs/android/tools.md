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
