import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:openstrap_edge/baseline/sync.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('wrist exchange uses collector route and secure credential; errors cannot become confirmations', () async {
    sqfliteFfiInit(); databaseFactory=databaseFactoryFfi;
    await databaseFactory.deleteDatabase(p.join(await getDatabasesPath(),'baseline_outbox.db'));
    FlutterSecureStorage.setMockInitialValues({'baseline_collector_token':'device-only-test-token'});
    var fail=false; var requests=0;
    final collector=BaselineSync(client:MockClient((request) async {
      requests++;
      expect(request.url.path,'/api/collector');
      expect(request.url.queryParameters,{'view':'wrist-alarms'});
      expect(request.headers['Authorization'],'Bearer device-only-test-token');
      expect(jsonDecode(request.body)['band_id'],'band-a');
      return fail ? http.Response('{"error":"offline"}',503) : http.Response('{"revision":4,"band_id":"band-a","alarms":[]}',200);
    }));
    await collector.initialize();
    expect((await collector.exchangeWristAlarms({'band_id':'band-a'}))['revision'],4);
    fail=true;
    await expectLater(collector.exchangeWristAlarms({'band_id':'band-a'}),throwsStateError);
    expect(requests,2);
    await collector.disconnect();
    await expectLater(collector.exchangeWristAlarms({'band_id':'band-a'}),throwsStateError);
    expect(requests,2,reason:'disconnected collector must not make authenticated requests');
  });
}
