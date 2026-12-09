import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../ui2/theme.dart';
import 'lava_backdrop.dart';

class BaselineLegalScreen extends StatelessWidget {
  const BaselineLegalScreen({super.key});

  Future<void> _source(BuildContext context) async {
    try {
      final data = await rootBundle.load(
        'assets/legal/baseline-band-source.zip',
      );
      if (!context.mounted) return;
      final box = context.findRenderObject() as RenderBox?;
      await Share.shareXFiles(
        [
          XFile.fromData(
            data.buffer.asUint8List(),
            mimeType: 'application/zip',
            name: 'BaselineBand-source.zip',
          ),
        ],
        fileNameOverrides: ['BaselineBand-source.zip'],
        subject: 'Baseline Band source code',
        sharePositionOrigin: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
      );
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'The source archive could not be opened. Please try again.',
            ),
          ),
        );
      }
    }
  }

  void _text(BuildContext context, String title, List<String> assets) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _LegalText(title: title, assets: assets),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Privacy and source')),
    body: BaselineLavaBackdrop(
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text('Baseline Band', style: B.title),
          const SizedBox(height: 12),
          const Text(
            'An independent, modified OpenStrap Edge build. Not affiliated with WHOOP. Your readings are processed on this iPhone.',
            style: B.body,
          ),
          const SizedBox(height: 24),
          ListTile(
            title: const Text('Standalone privacy notice'),
            onTap: () =>
                _text(context, 'Privacy notice', ['standalone-privacy.txt']),
          ),
          ListTile(
            title: const Text('License and notices'),
            subtitle: const Text('AGPL-3.0 and upstream attributions'),
            onTap: () => _text(context, 'License and notices', [
              'NOTICE.txt',
              'LICENSE.txt',
            ]),
          ),
          ListTile(
            title: const Text('Original tools privacy details'),
            onTap: () => _text(context, 'Original tools privacy', [
              'upstream-privacy.txt',
            ]),
          ),
          ListTile(
            title: const Text('Share this build’s source code'),
            subtitle: const Text(
              'Includes code and build inputs; no readings or credentials',
            ),
            onTap: () => _source(context),
          ),
          ListTile(
            title: const Text('Third-party software licenses'),
            onTap: () => showLicensePage(
              context: context,
              applicationName: 'Baseline Band',
            ),
          ),
        ],
      ),
    ),
  );
}

class _LegalText extends StatelessWidget {
  const _LegalText({required this.title, required this.assets});
  final String title;
  final List<String> assets;
  Future<String> _load() async => (await Future.wait(
    assets.map((asset) => rootBundle.loadString('assets/legal/$asset')),
  )).join('\n\n');
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: FutureBuilder<String>(
      future: _load(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Text(
              'This notice could not be loaded. Go back and try again.',
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        return SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: SelectableText(
            snapshot.data!,
            style: B.body.copyWith(color: B.ink),
          ),
        );
      },
    ),
  );
}
