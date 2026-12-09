# Baseline Band — personal OpenStrap Edge build

Modified November 30, 2026 from OpenStrap Edge commit
`97804b45a1194b53175d18a5579a28df21e36a5c`. The upstream AGPL-3.0 license and
notices are retained. This is a personal build, not an official OpenStrap or WHOOP release. Its
source is published under the same AGPL-3.0 license as upstream.

The WHOOP-first custom Today screen is enabled by `--dart-define=BASELINE_PERSONAL_BUILD=true`.
It separates live heart rate, latest stored observation, phone receive time,
and last confirmed server upload. It provides a tracker sign-in, automatic
uploads, a durable outbox, retry, manual sync, tracker/chat links and access to
the original detailed tools. Original BLE ACK ordering and decoders are unchanged.

Only saved primary-band HR minute averages and supported daily metrics are
uploaded. Old history before November 30 stays local; missing or unknown-source
metrics are not substituted. This cutoff follows the owner's reported first
wear date, not a conclusion about why the old records exist. Actual raw records
from this band must still be inspected before attributing the old dates to
history, a clock problem, or any other cause.

The native collector uses `/api/collector` and `/api/biometrics` on the existing
Baseline backend. Point it at your own backend with `--dart-define=BASELINE_ORIGIN=...`. An upload credential expires after 90 days, after which the owner
signs in again. It is not a dashboard credential and cannot read or change
any other records. See PRIVACY.md for network behavior.

The build uses Flutter 3.41.6. Personal signing values go only into the
ignored ios/Config/Signing.xcconfig; use your own app ID.


The companion contains no anatomy/organ view. Its main screen prioritizes live
WHOOP HR, battery and today's saved sleep/HRV/RHR/respiratory measurements.
Recovery and strain tiles expose the original saved OpenStrap estimates, not
WHOOP proprietary scores, together with each day's saved absence reason when
analysis abstains. Today's recovery uses the existing settled-night gate and
frozen morning headline. These tiles work before tracker sign-in and never substitute an older night.
The smaller Baseline connection section enables delivery; the tracker remains
the home for broader context and its saved ChatGPT conversation.

When whole-night breathing is withheld, the companion separately shows a
descriptive sleep-window median from accepted estimates wholly inside the
selected saved main sleep. Prior-calendar-day estimates are included when the
sleep crosses midnight, respecting the first-wear cutoff. This is labelled as
unvalidated for the whole night. Canonical respiratory rate, its quality gate,
history graph and tracker uploads stay unchanged. GPT receives the summary
as separately labelled context with its estimate count and endpoint times.

Automatic delivery runs on band-state changes (debounced), foreground timer,
resume, completed headless drains, and iOS background tasks. Background requests
have a bounded time/batch budget. The OS can suspend or terminate any run;
undelivered batches remain durable. Keychain credentials are device-only and
available after first unlock. A real background interval is not guaranteed.

Build84 introduces a bundled native SceneKit band (`assets/baseline/band.usdz`)
with a one-second full turn whenever the screen returns to foreground and on
tap. Editable geometry is in `design/band/band.blend`; `create_band.py` rebuilds
it. The owner's personal intro deliberately ignores Reduce Motion. The charging
halo retains the system animation gate, and all decorative renderers/tickers
stop when the app is not active. Native fallback is available on load failure;
a fallback screenshot does not verify 3D operation.

Charging UI uses the band's reported charging flag and battery percentage,
with the active label/glow gated on an actual connected band. Disconnected
cached charging is explicitly labeled as last reported. A single light haptic
requires a fresh band charging-start timestamp on an already connected link
while the app is resumed; reconnect, initial cache and old events do not tap.
These visual changes leave the automatic collector/upload paths unchanged.

Build100 adds Poke wrist control over the existing authenticated collector route
(`/api/collector?view=wrist-alarms`). The private MCP server exposes
`set_wrist_alarm`, `get_wrist_alarm_status`, `stop_wrist_alarm`, and
`cancel_wrist_alarm`. Remote one-shots and weekly alarms share one canonical
scheduler; the band stores only the earliest future occurrence. Remote alarms
are not migrated into recurring weekday rows. Device-bound cancellation barriers
prevent a stale fetch from restoring a locally cancelled alarm. Stop uses the
generation-specific STOP_HAPTICS body and reports accepted only after a correlated
success response; it leaves future alarms intact. Stop requests expire after two
minutes. Delivery polls are throttled to ten seconds while iOS grants runtime and
also run after committed headless drains, before the band disconnects. They do
not change history ingestion or commit-before-ACK ordering. A queued command is
not a confirmed hardware action; iOS can suspend delivery. The next confirmed
alarm runs on the band without the phone. Later slots need runtime/reconnection.

Some WHOOP 4.0 firmware explicitly returns status 3 (unsupported) for
STOP_HAPTICS. Only on that explicit response, the personal build falls back to
acknowledged DISABLE_ALARM, saves restoration intent before clearing the hardware
slot, and immediately re-arms the next future occurrence from the unchanged
weekly/remote schedules. The restoration marker survives app interruption. A
refusal is reported as failed; no reply remains unconfirmed. Generic Harvard
STOP_HAPTICS body 00 is sourced from NOOP's Commands.swift; Gen5 retains the
pinned revision-1 body. Neither path sends destructive device commands.

Build101 (December 7, 2026) installs the focused Explore cleanup: nine
destinations using the approved Overview visual style. Native release build and
code-signature verification passed. Device app readback confirmed 0.13.0 (101),
and the app launched successfully on the owner’s iPhone. 

Build102 adds a soft blue/lavender lava-lamp background to Explore. The pools
rise and fall over a 24-second cycle while cards remain stationary. Only the
background repaints. Motion pauses offscreen, in the background, and with Reduce
Motion. Six Explore checks and targeted analysis passed; release build and
signature verification passed. Device readback confirmed build102, and launch
succeeded on the owner’s iPhone.

Build103 (December 7, 2026) installs the reviewed original-gradient motion and
icon cleanup. The original atmosphere image gently flows, with a blue main page
and a single rose tone on Explore. Session-wide pause/resume, Reduce Motion,
route coverage, and app background gating are supported. All100 baseline checks
passed; targeted analysis was clean. The native release build, signature, compiled
shader, source image, and icon assets were verified. Device readback confirmed
0.13.0 (103), and the app launched successfully on the owner’s iPhone.

Build104 removes the pause button from the main Overview page at the owner’s
explicit request. The date row contains only the date and sync action. Four
main-screen checks and render inspection passed; the signed release was
installed and launched on the owner’s iPhone. Overview intentionally has no
pause control; this owner preference overrides the general antislop motion-control
suggestion for that page.

Build105 removes every remaining decorative-background pause button from History,
Explore, signals, metric details, exercise, welcome, and the GPT handoff. The
shared manual pause/play control and state are deleted. The owner explicitly
wants no manual background playback controls anywhere in the companion; do not
reintroduce them under generic design-skill guidance. Automatic lifecycle and
OS Reduce Motion behavior remain. All99 baseline checks passed, changed-file
analysis was clean, and signed build105 was installed and launched on the iPhone.
