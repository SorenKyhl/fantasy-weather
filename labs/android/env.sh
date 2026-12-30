# Source from bash or zsh. Everything is local to this shell.
export HOMEBREW_NO_AUTO_UPDATE=1 FLUTTER_SUPPRESS_ANALYTICS=true
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
export ANDROID_SDK_ROOT="$ANDROID_HOME"
export GLOBE_TOOLS="${GLOBE_TOOLS:-$HOME/Library/Android/fantasy}"
# AGP 9.3.1's lint parser calls List.removeLast() (Java 21) on the
# firebase_core plugin. Only the Gradle runtime needs the newer JVM.
export JAVA_HOME="${GLOBE_GRADLE_JDK:-$GLOBE_TOOLS/jdk21/Contents/Home}"
export GLOBE_MEDIA="${GLOBE_MEDIA:-$HOME/orchestrate/fantasy-weather/media/android}"
export PATH="$GLOBE_TOOLS/flutter/bin:$JAVA_HOME/bin:$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$ANDROID_HOME/cmake/3.22.1/bin:$PATH"
export ANDROID_AVD_HOME="${ANDROID_AVD_HOME:-$GLOBE_TOOLS/avd}"
export GLOBE_DEPS="${GLOBE_DEPS:-$GLOBE_TOOLS/deps}"
