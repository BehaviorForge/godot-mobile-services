"""Build the opt-in AAR against hash-checked compile-only dependencies."""
from pathlib import Path
import hashlib, os, subprocess, tempfile, zipfile

root = Path(__file__).resolve().parents[2]
src = root / 'android/google'
cache = root / 'build/google'
cache.mkdir(parents=True, exist_ok=True)
sdk = Path(os.environ.get('ANDROID_HOME') or os.environ['ANDROID_SDK_ROOT'])
platform = 'android-' + os.getenv('ANDROID_API', '35')
cp = [sdk / 'platforms' / platform / 'android.jar']
out = root / 'example/addons/mobile_services'
with tempfile.TemporaryDirectory(dir=cache) as tmp:
    work = Path(tmp)
    with zipfile.ZipFile(os.environ['GODOT_ANDROID_TEMPLATE']) as template:
        (work/'engine.aar').write_bytes(template.read('libs/release/godot-lib.template_release.aar'))
    with zipfile.ZipFile(work/'engine.aar') as aar:
        (work/'engine.jar').write_bytes(aar.read('classes.jar'))
    cp.append(work/'engine.jar')
    for line in (src/'dependencies.lock').read_text().splitlines():
        dep, digest = line.split()
        group, artifact, version = dep.split(':')
        file = cache / (artifact + '.aar')
        if not file.exists() or hashlib.sha256(file.read_bytes()).hexdigest() != digest:
            url = f'https://dl.google.com/dl/android/maven2/{group.replace(".", "/")}/{artifact}/{version}/{artifact}-{version}.aar'
            subprocess.run(['curl', '-fsSL', '--retry', '3', '-o', str(file), url], check=True)
        data = file.read_bytes()
        if hashlib.sha256(data).hexdigest() != digest:
            raise SystemExit(f'Checksum failed for {dep}')
        jar = work / (artifact + '.jar')
        with zipfile.ZipFile(file) as aar:
            jar.write_bytes(aar.read('classes.jar'))
        cp.append(jar)
    subprocess.run(['javac', '--release', '11', '-proc:none', '-classpath', os.pathsep.join(map(str, cp)),
                    '-d', str(work/'classes'), str(src/'GoogleServices.java')], check=True)
    subprocess.run(['jar', 'cf', str(work/'classes.jar'), '-C', str(work/'classes'), '.'], check=True)
    with zipfile.ZipFile(out/'BFGoogleServices.aar', 'w') as archive:
        archive.write(src/'AndroidManifest.xml', 'AndroidManifest.xml')
        archive.write(work/'classes.jar', 'classes.jar')
        archive.writestr('proguard.txt', '-keep class org.behaviorforge.mobile.GoogleServices { *; }\n')
        archive.writestr('R.txt', '')
