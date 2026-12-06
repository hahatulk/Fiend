set -euo pipefail

keystore=$(mktemp)
trap 'rm -f "$keystore"' EXIT
printf '%s' "$ANDROID_KEYSTORE_BASE64" | base64 -d > "$keystore"
export FIEND_ANDROID_KEYSTORE="$keystore" FIEND_ANDROID_KEY_ALIAS=fiend
export ANDROID_NDK_HOME="$ANDROID_HOME/ndk/30.0.16248370"
rustup target add aarch64-linux-android armv7-linux-androideabi x86_64-linux-android
cargo install --locked cargo-ndk --version 4.1.2
(cd fiend-android && ./gradlew --no-daemon lintRelease testDebugUnitTest assembleRelease)
sh tools/package/android-module.sh
apk=fiend-android/app/build/outputs/apk/release/app-release.apk
signer=$(find "$ANDROID_HOME/build-tools" -name apksigner | sort -V | tail -1)
"$signer" verify --verbose "$apk"
actual=$("$signer" verify --print-certs "$apk" | sed -n 's/.*certificate SHA-256 digest: //p' | sort -u)
expected=$(openssl x509 -in fiend-android/release-cert.pem -outform DER | sha256sum | cut -d ' ' -f1)
[[ $actual == "$expected" ]] || { echo "APK certificate differs from release-cert.pem" >&2; exit 1; }
version=${CI_COMMIT_TAG#v}
mkdir dist
cp "$apk" "dist/fiend-$version-android.apk"
cp "target/module/fiend-module-$version.zip" "dist/fiend-$version-android-module.zip"
