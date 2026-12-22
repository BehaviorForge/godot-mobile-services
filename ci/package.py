"""Build a Godot project overlay. No recursive globbing of the game or editor cache."""
import hashlib
from pathlib import Path
import re
import zipfile

root = Path(__file__).resolve().parents[1]
example = root/'example'
addon = Path('addons/mobile_services')
native = Path('ios/plugins/MobileServices')
files = [addon/x for x in ('plugin.cfg','plugin.gd','services.gd','MobileServices.aar','BFGoogleServices.aar')]
files += [native/f'MobileServices.{ext}' for ext in ('gdip','debug.a','release.a')]
version = re.search(r'version="([0-9.]+)"', (example/addon/'plugin.cfg').read_text())[1]
dest = root/'dist'
dest.mkdir(exist_ok=True)
archive = dest/f'godot-mobile-services-{version}.zip'
with zipfile.ZipFile(archive,'w',zipfile.ZIP_DEFLATED) as z:
    for path in files:
        source = example/path
        if not source.is_file() or source.is_symlink() or source.stat().st_size == 0:
            raise ValueError(f'Invalid asset {path}')
        z.write(source, str(path))
    z.write(example/'icon.svg', str(addon/'icon.svg'))
    z.writestr(str(addon/'README.md'), (root/'README.md').read_text().replace('src="example/icon.svg"', 'src="icon.svg"'))
    for name in ['DEPENDENCIES.md','LICENSE']:
        if (root/name).is_file():
            z.write(root/name,str(addon/name))
with zipfile.ZipFile(archive) as z:
    if z.testzip(): raise ValueError('Broken zip')
(dest/'SHA256SUMS').write_text(hashlib.sha256(archive.read_bytes()).hexdigest()+'  '+archive.name+'\n')
print(archive)
