import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/baseline/build.dart';
import 'package:openstrap_edge/baseline/payload.dart';
import 'package:openstrap_edge/sync/update_service.dart';
import 'package:openstrap_edge/telemetry/health_uploader.dart';

void main() {
  test(
    'standalone compilation overrides personal integration',
    () {
      expect(baselineStandaloneBuild, true);
      expect(baselineCompanionBuild, true);
      expect(baselinePersonalBuild, false);
      expect(baselineOrigin, isEmpty);
      expect(kHealthDataContributionEnabled, false);
      expect(kSideloadOtaEnabled, false);
    },
    skip: !baselineStandaloneBuild
        ? 'Run with BASELINE_STANDALONE_BUILD=true'
        : false,
  );
}
