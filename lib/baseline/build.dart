/// The shareable build uses the same on-device companion UI, without the
/// owner's tracker, upload credentials, or remote wrist-command integration.
const baselineStandaloneBuild = bool.fromEnvironment(
  'BASELINE_STANDALONE_BUILD',
);
const baselinePersonalBuild =
    !baselineStandaloneBuild && bool.fromEnvironment('BASELINE_PERSONAL_BUILD');
const baselineCompanionBuild = baselinePersonalBuild || baselineStandaloneBuild;
