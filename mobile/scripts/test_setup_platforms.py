import subprocess, sys, tempfile, textwrap
from pathlib import Path

HERE = Path(__file__).parent

MANIFEST = '<manifest xmlns:android="http://schemas.android.com/apk/res/android">\n    <application android:label="x">\n    </application>\n</manifest>\n'
PLIST = '<?xml version="1.0"?>\n<plist version="1.0">\n<dict>\n\t<key>CFBundleName</key>\n\t<string>app</string>\n</dict>\n</plist>\n'
POD = "# Uncomment this line to define a global platform for your project\n# platform :ios, '12.0'\n"
KTS = textwrap.dedent('''\
    android {
        namespace = "br.com.familia"
        compileOptions {
            sourceCompatibility = JavaVersion.VERSION_11
        }
        defaultConfig {
            minSdk = flutter.minSdkVersion
        }
    }
    flutter { source = "../.." }
''')
GROOVY = textwrap.dedent('''\
    android {
        compileOptions {
            sourceCompatibility JavaVersion.VERSION_1_8
        }
        defaultConfig {
            minSdkVersion flutter.minSdkVersion
        }
    }
    dependencies {
        implementation "x:y:1"
    }
''')

def build(root: Path, gradle_name: str, gradle_text: str):
    (root / "pubspec.yaml").write_text("name: x\n")
    for rel, txt in {
        "android/app/src/main/AndroidManifest.xml": MANIFEST,
        f"android/app/{gradle_name}": gradle_text,
        "ios/Runner/Info.plist": PLIST,
        "ios/Podfile": POD,
    }.items():
        f = root / rel; f.parent.mkdir(parents=True, exist_ok=True); f.write_text(txt)

def run(root):
    return subprocess.run([sys.executable, str(HERE / "setup_platforms.py"), str(root)], capture_output=True, text=True)

for name, text in (("build.gradle.kts", KTS), ("build.gradle", GROOVY)):
    with tempfile.TemporaryDirectory() as d:
        root = Path(d); build(root, name, text)
        r = run(root); assert r.returncode == 0, r.stderr
        snap1 = {p: p.read_text() for p in root.rglob("*") if p.is_file() and not p.name.endswith(".bak")}
        g = (root / f"android/app/{name}").read_text()
        assert "desugar_jdk_libs" in g and "minSdk" in g and ("= 23" in g or " 23" in g), g
        assert ("isCoreLibraryDesugaringEnabled = true" in g) if name.endswith("kts") else ("coreLibraryDesugaringEnabled true" in g)
        m = (root / "android/app/src/main/AndroidManifest.xml").read_text()
        assert m.count("ACCESS_FINE_LOCATION") == 1 and "POST_NOTIFICATIONS" in m and m.index("uses-permission") < m.index("<application")
        pl = (root / "ios/Runner/Info.plist").read_text()
        assert "NSLocationWhenInUseUsageDescription" in pl and "<string>location</string>" in pl and pl.rstrip().endswith("</plist>")
        assert "platform :ios, '13.0'" in (root / "ios/Podfile").read_text()
        # idempotência
        r2 = run(root); assert r2.returncode == 0
        snap2 = {p: p.read_text() for p in root.rglob("*") if p.is_file() and not p.name.endswith(".bak")}
        assert snap1 == snap2, "segunda execução alterou arquivos"
        print("ok", name)

with tempfile.TemporaryDirectory() as d:
    r = subprocess.run([sys.executable, str(HERE / "setup_platforms.py"), d], capture_output=True, text=True)
    assert r.returncode != 0 and "flutter create" in (r.stderr + r.stdout)
    print("ok sem projeto")
