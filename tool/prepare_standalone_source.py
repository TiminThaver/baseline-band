"""Bundle source and notices for the standalone distribution, without secrets."""
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
import json
import shutil
import subprocess

root = Path(__file__).resolve().parents[1]
# Build tools create local files beside source (including Xcode user state).
# Only package version-controlled inputs, never newly created local artifacts.
tracked = set(subprocess.check_output(
    ['git', '-C', str(root), 'ls-files', '-z'],
).decode().split('\0'))
legal = root / 'assets/legal'
legal.mkdir(parents=True, exist_ok=True)
for source, target in [('LICENSE','LICENSE.txt'), ('NOTICE.md','NOTICE.txt'),
                       ('PRIVACY.md','upstream-privacy.txt'),
                       ('STANDALONE_PRIVACY.md','standalone-privacy.txt')]:
    shutil.copyfile(root / source, legal / target)

roots = ['lib','assets','shaders','ios','android','tool']
files = ['pubspec.yaml','pubspec.lock','analysis_options.yaml','l10n.yaml',
         'LICENSE','NOTICE','NOTICE.md','TRADEMARKS.md','PRIVACY.md',
         'STANDALONE_PRIVACY.md','STANDALONE_BUILD.md','README.md']
excluded_parts = {'Pods','build','.dart_tool','.symlinks','ephemeral','.git',
                  '__pycache__','fastlane','Config.private','design'}
excluded_names = {'Signing.xcconfig','Generated.xcconfig',
                  'flutter_export_environment.sh','GoogleService-Info.plist',
                  'local.properties','key.properties','baseline-band-source.zip',
                  'source-manifest.json'}
archive = legal / 'baseline-band-source.zip'
included = []
with ZipFile(archive, 'w', ZIP_DEFLATED, compresslevel=6) as bundle:
    for name in roots:
        for path in sorted((root/name).rglob('*')):
            rel = path.relative_to(root)
            if not path.is_file() or path.is_symlink(): continue
            if rel.as_posix() not in tracked: continue
            if any(part in excluded_parts for part in rel.parts): continue
            if path.name in excluded_names: continue
            if path.name.startswith('.env') or path.suffix in {'.p8','.p12','.mobileprovision','.db','.sqlite','.jks','.keystore'}: continue
            if path.name.startswith('._') or path.name == '.DS_Store': continue
            if rel.as_posix() == 'ios/Runner.xcworkspace/contents.xcworkspacedata':
                # CocoaPods restores the portable Pods project on a clean checkout.
                bundle.writestr('BaselineBand-source/' + rel.as_posix(),
                    '<?xml version="1.0" encoding="UTF-8"?>\n'
                    '<Workspace version="1.0"><FileRef location="group:Runner.xcodeproj"/>'
                    '<FileRef location="group:Pods/Pods.xcodeproj"/></Workspace>\n')
            else:
                bundle.write(path, 'BaselineBand-source/' + rel.as_posix())
            included.append(rel.as_posix())
    for name in files:
        path = root/name
        if path.is_file():
            bundle.write(path, 'BaselineBand-source/' + name)
            included.append(name)
    for name in ['create_band.py','band.blend']:
        path = root/'design/band/black-knit-v1'/name
        if path.is_file():
            bundle.write(path,'BaselineBand-source/design/band/black-knit-v1/'+name)
            included.append('design/band/black-knit-v1/'+name)
manifest = {'files': len(included), 'archiveBytes': archive.stat().st_size,
            'excluded': ['device data','signing credentials','build outputs','review captures']}
(legal/'source-manifest.json').write_text(json.dumps(manifest,indent=2)+'\n')
print(json.dumps(manifest))
