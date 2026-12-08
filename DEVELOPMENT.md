# Development setup

Tool versions (Flutter, Java, Android SDK) are pinned in `mise.toml`.

## 1. Tools

Install `git` and `curl` with your package manager, then:

```bash
curl https://mise.run | sh     # mise; installs to ~/.local/bin

git clone -b chutz https://github.com/chutzimir/smoothssh.git
cd smoothssh
mise trust
mise install
```

## 2. Android SDK packages

```bash
mise x -- sh -c 'android --no-metrics --sdk="$ANDROID_HOME" sdk install platform-tools platforms/android-37.0 build-tools/36.0.0 ndk/28.2.13676358'
mise x -- flutter doctor
```

Only the "Flutter" and "Android toolchain" sections need to pass. The first
build downloads anything else it needs.

## 3. Signing key

Release builds are signed with `~/.android/debug.keystore`. Copy it from the old
PC **before the first build**:

```bash
mkdir -p ~/.android
scp OLD_PC:.android/debug.keystore ~/.android/
```

With a different key, Android refuses to update the installed app. You would have
to uninstall it, which deletes its data (export a backup in the app first).

## 4. Pair the phone (wireless)

The phone and PC must be on the same network.

1. Settings > About phone: tap **Build number** 7 times.
2. Settings > System > Developer options: turn on **Wireless debugging** and open it.
3. Tap **Pair device with pairing code**, then use the address and code it shows:

   ```bash
   mise x -- adb pair PHONE_IP:PAIRING_PORT
   ```

4. Go back to the Wireless debugging screen and use the address there. Its port
   is **not** the pairing port:

   ```bash
   mise x -- adb connect PHONE_IP:PORT
   mise x -- adb devices
   ```

Pairing is needed once per PC. The connect port changes, so if the phone goes
missing (e.g. after a reboot), check that Wireless debugging is still on and
repeat step 4.

For USB instead: turn on **USB debugging**, plug in, and accept the prompt.

## 5. Build and install

```bash
mise x -- flutter pub get
mise x -- flutter build apk --release --target-platform android-arm64
mise x -- adb install -r build/app/outputs/flutter-apk/app-release.apk
```

`install -r` keeps the app's data. Don't use `flutter install`: it may uninstall
the app first.

To build, install and run in one go:

```bash
mise x -- flutter run --release
```

If adb reports "more than one device", pick one from `adb devices`:
`adb -s SERIAL install -r ...` or `flutter run --release -d SERIAL`.
