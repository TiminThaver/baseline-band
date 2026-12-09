# Selected Baseline Band visual direction — 2026-12-03

User-selected visual: /tmp/codex-remote-attachments/01a225c7-367c-7c11-a8fc-a2c8f1981e04/C9D183C5-EED2-4636-9ACA-7D431EFF9E56/1-Pasted-Image-1.jpg

## Asset catalog
- Full-screen luminous backdrop: assets/baseline/overview-atmosphere.png (887 × 1774 RGB, 1,173,666 bytes), generated with built-in image generation from the selected reference; original preserved under Codex generated_images. Prompt: smooth noise-free #f7f8fc near-white field, powder-blue halo centered x65% y29%, faint lilac upper-right/under band; no text, objects or UI.
- Black 3D band: existing bundled native USDZ / SceneKit renderer; tap/launch spin and charging overlay preserved. Existing transparent PNG remains the platform fallback, enlarged for this layout. Product model geometry and renderer not re-created from the screenshot.
- Dotted live numerals: bundled Doto variable font from https://github.com/google/fonts/tree/main/ofl/doto, assets/fonts/Doto/Doto.ttf; unmodified OFL.txt retained beside it; ROND=100, weight500. No runtime font request.
- Icons: existing Baseline glyph assets; charging/battery from the bundled Material icon family. Preserve navigation labels and accessibility.
- Mini trends: dynamic rendering from actual recent observations or saved daily values. No rasterized, invented ECG/sleep-stage chart. Missing dates remain gaps, window summary is never substituted into canonical breathing history.

## Design constraints
WHOOP-forward, black band, no organs or other model selectors. Date is local and dynamic. The preview label and illustrative values are not production content. Metric rows retain their detail actions; history, extended metrics, upload/connect, charging and GPT flows retain their existing handlers.

## Verification
76 Baseline checks passed, including selected overview, missing values, timestamped live chart, narrow large text, all ten metric actions, historical days, charging/haptics, and GPT receiving context. Analyzer clean. See design-qa.md for normalized visual comparisons. Physical native appearance is a separate check from Flutter golden rendering.
