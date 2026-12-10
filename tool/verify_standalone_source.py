"""Check the actual bundled source before building a shareable release."""
from pathlib import Path, PurePosixPath
from zipfile import ZipFile
import re
import subprocess


def verify(root, archive):
    errors = []
    tracked = set(subprocess.check_output(
        ['git', '-C', str(root), 'ls-files', '-z'],
    ).decode().split('\0'))
    with ZipFile(archive) as bundle:
        for name in bundle.namelist():
            parts = PurePosixPath(name).parts
            if not parts or parts[0] != 'BaselineBand-source' or '..' in parts:
                errors.append(f'Invalid archive path: {name}')
                continue
            rel = Path(*parts[1:])
            if rel.as_posix() not in tracked:
                errors.append(f'Untracked file in source bundle: {rel}')
            if (re.search(r'\.(db|sqlite\d*|p8|p12|mobileprovision|jks|keystore)(-wal|-shm)?$', name)
                    or rel.name.startswith('.env')
                    or rel.name in {'Signing.xcconfig', 'GoogleService-Info.plist',
                                    'key.properties', 'local.properties'}):
                errors.append(f'Private file in source bundle: {rel}')
            data = bundle.read(name)
            if re.search(rb'-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----', data):
                errors.append(f'Private key in source bundle: {rel}')
            if rel.as_posix() == 'ios/Runner.xcworkspace/contents.xcworkspacedata':
                expected = ('<?xml version="1.0" encoding="UTF-8"?>\n'
                            '<Workspace version="1.0"><FileRef location="group:Runner.xcodeproj"/>'
                            '<FileRef location="group:Pods/Pods.xcodeproj"/></Workspace>\n').encode()
            elif (root / rel).is_file():
                expected = (root / rel).read_bytes()
            else:
                errors.append(f'Source no longer exists: {rel}')
                continue
            if data != expected:
                errors.append(f'Stale bundled source: {rel}')
        for required in ['lib/baseline/build.dart', 'lib/baseline/payload.dart',
                         'STANDALONE_PRIVACY.md', 'LICENSE', 'pubspec.yaml']:
            if f'BaselineBand-source/{required}' not in bundle.namelist():
                errors.append(f'Missing source: {required}')
    return errors


if __name__ == '__main__':
    root = Path(__file__).resolve().parents[1]
    errors = verify(root, root / 'assets/legal/baseline-band-source.zip')
    if errors:
        raise SystemExit('\n'.join(errors))
    print('Bundled source matches current files; no signing keys or device databases.')
