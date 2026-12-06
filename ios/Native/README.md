# iOS native foundation

`NativeServicesProbe` is an internal UIKit and SwiftUI app with its own bundle ID and data container.
The main app still builds through `tools/ios/build.sh` and `tools/ios/ipa.sh`.

The probe starts the existing C network and store services on one Swift actor. A C worker reads a
bundled JSON fixture. The actor delivers its callback and pumps the store until a second worker
read confirms the new value on disk. UIKit pauses the check in the background and resumes it
when the scene becomes active. The probe finishes when it can show a pass or failure.
Its link checks cover SDL and OpenGL ES. This slice covers network callback delivery and store
persistence. Playback, downloads, cast, and account sync still use their legacy lifecycle.

- Local check with `bash tests/iosservices/run.sh` for loopback HTTP, file callbacks, and persistence.
- Run **iOS IPA** manually from the Actions tab. A successful build on `main` publishes the unsigned
  reference IPA and its checksum in Releases as **Nightly #<build number>**. The probe IPA is in
  the workflow artifacts. The reference artifact omits private integration keys. Use the owner's
  matching configuration for comparisons that require those integrations.
- On an iPhone and an iPad, sign and install the probe. Confirm **C services passed** on launch,
  repeat after relaunch, then background and resume during the check. Build and packaging
  success establishes neither device compatibility nor performance.
