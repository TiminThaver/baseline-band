# Standalone Baseline Band

This flavor uses the approved companion UI and the original on-device band
collection and analysis. It needs no private Baseline tracker. The personal
flavor remains selected with `BASELINE_PERSONAL_BUILD=true`.

Standalone compilation uses:

```
BASELINE_STANDALONE_BUILD=true
BASELINE_PERSONAL_BUILD=false
ENABLE_HEALTH_DATA_CONTRIBUTION=false
ENABLE_SIDELOAD_OTA=false
```

The standalone flag takes precedence if both companion flags are supplied.
Tracker credentials are not read and tracker network operations are disabled.
Use a distinct app identifier and App Group when signing a standalone archive.
The prepared identifiers are `com.example.baselineband.standalone` and
`group.com.example.baselineband.standalone`; the widget and watch use matching
suffixes. The user's existing personal installation has a different identifier.

Run `python3 tool/prepare_standalone_source.py` before building. It packages the
licenses, privacy notice, and corresponding application source into local assets.
The archive excludes device databases, credentials, signing configuration,
generated build outputs, and review captures. Configure your own Apple signing
identifiers in `ios/Config/Signing.xcconfig` when rebuilding the source archive.

Install Flutter 3.41.6, resolve the pinned packages with `flutter pub get`, then
run the standalone build script. Apple's distribution certificate and profiles
belong to the developer account; private keys are never included in source.

TestFlight still requires a separate App Store Connect app record, an uploaded
and processed build, beta metadata, and Apple's external beta approval before
the first external tester can install it. The owner deferred Apple's updated
Paid Apps Agreement on December 7, 2026; App Store Connect's New App flow was
blocked by that agreement at the time of preparation.
