# Baseline Band standalone privacy

Last updated: December 7, 2026.

This notice covers the standalone Baseline Band TestFlight build distributed by its
developer. It is a modified OpenStrap Edge build. It is independent
of WHOOP and does not require a Baseline tracker account.

## Band readings and storage

Bluetooth readings, saved heart rate, sleep, and derived health estimates are
processed on your iPhone. Your local tracking window starts when you first open
this standalone installation. A fresh install does not contain another person's
readings. Estimates are not medical measurements or a diagnosis.

This build disables the private Baseline tracker connection, automatic tracker
uploads, remote Poke wrist commands, health-database contribution, and sideload
update checks. It never loads a Baseline tracker upload credential. Ordinary
local band alarms and Bluetooth collection remain available.

## Optional ChatGPT and other AI providers

AI review is optional. Before a review, the app shows the readings it proposes
to send and asks you to confirm. If you proceed, your chosen provider receives
that text. ChatGPT sign-in, model access, and normal account limits belong to
your own ChatGPT account. Alternative providers use the credentials you enter.
You can use band collection and saved readings without configuring AI.

## Optional Apple Health

Apple Health integration requires your permission. The types selected in its
setup can be read or written on your device. Apple's Health and iCloud settings
govern any subsequent Apple-managed synchronization. You can change permissions
in iOS Settings.

## Optional diagnostics and issue reports

Crash diagnostics are off until you explicitly enable them. The original
diagnostics tools use Firebase for crash, device, and performance information.
The Report an issue tool previews its contents before sending anything to the
original OpenStrap report service. Health-data attachments are optional and off
by default. Local sharing goes only to the destination you select in iOS.

## Optional connected tools

Connected integrations require their own setup. Barcode lookup sends a barcode
to Open Food Facts. Weather lookup is opt-in and sends a rounded location to
Open-Meteo. Intervals.icu receives wellness or workout records only after its
integration is connected. Philips Hue discovery and control require your setup.
Provider sign-ins communicate with the provider you select. The original
OpenStrap privacy notice describes these inherited tools in greater detail.

## Export, removal, and TestFlight

Use Band settings, Export and backup to make a local copy. Resetting app data or
removing the app removes its local data subject to iOS backup behavior. Copies
you already exported or sent to an optional provider must be managed there.

Apple distributes the beta through TestFlight and may receive TestFlight feedback,
crash reports, and diagnostic information under Apple's TestFlight terms. No
payment or Baseline tracker subscription is required by this standalone build.

## Licenses and source

OpenStrap Edge's AGPL-3.0 license and third-party notices are retained. The app's
Privacy and source screen includes the license and a shareable source archive
for this modified build. The source archive contains build inputs, not device
readings, account credentials, or signing keys.
