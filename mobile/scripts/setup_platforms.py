#!/usr/bin/env python3
"""Ajusta as pastas android/ e ios/ geradas por `flutter create .` para este app.

Uso (dentro de mobile/):   python3 scripts/setup_platforms.py
Idempotente: pode rodar de novo sem duplicar nada. Guarda cópias *.bak do que alterar.

O que faz:
  Android: permissões de localização/notificação, minSdk 23 (Firebase) e
           "core library desugaring" (exigido por flutter_local_notifications).
  iOS:     textos de permissão de localização, modo de fundo "location" e
           plataforma mínima 13.0 no Podfile.
NÃO faz (precisa do Xcode): ligar as capacidades "Push Notifications" e
"Background Modes > Location updates" no target Runner (veja docs/plataformas.md).
"""
import re
import shutil
import sys
from pathlib import Path

ROOT = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(".")
done, skipped = [], []


def read(p: Path) -> str:
    return p.read_text(encoding="utf-8")


def write(p: Path, s: str, what: str):
    shutil.copyfile(p, p.with_name(p.name + ".bak"))
    p.write_text(s, encoding="utf-8")
    done.append(f"{p}: {what}")


# ---------------------------------------------------------------- Android manifest
PERMS = [
    "android.permission.ACCESS_FINE_LOCATION",
    "android.permission.ACCESS_COARSE_LOCATION",
    "android.permission.FOREGROUND_SERVICE",
    "android.permission.FOREGROUND_SERVICE_LOCATION",
    "android.permission.POST_NOTIFICATIONS",
]


def patch_manifest(p: Path):
    s = read(p)
    faltam = [x for x in PERMS if x not in s]
    if not faltam:
        skipped.append(f"{p}: permissões já presentes")
        return
    linhas = "".join(f'    <uses-permission android:name="{x}"/>\n' for x in faltam)
    m = re.search(r"<application\b", s)
    if not m:
        skipped.append(f"{p}: <application> não encontrado (ajuste manualmente)")
        return
    write(p, s[: m.start()] + linhas + "    " + s[m.start():], f"+{len(faltam)} permissões")


# ---------------------------------------------------------------- Android gradle
DESUGAR_VER = "2.0.4"


def patch_gradle(p: Path):
    s = read(p)
    kts = p.suffix == ".kts"
    orig = s

    # minSdk 23 (Firebase)
    if kts:
        s = re.sub(r"minSdk\s*=\s*flutter\.minSdkVersion", "minSdk = 23", s)
    else:
        s = re.sub(r"minSdkVersion\s+flutter\.minSdkVersion", "minSdkVersion 23", s)

    # desugaring: dentro de compileOptions
    flag = "isCoreLibraryDesugaringEnabled = true" if kts else "coreLibraryDesugaringEnabled true"
    if "oreLibraryDesugaringEnabled" not in s:
        s, n = re.subn(r"(compileOptions\s*\{)", r"\1\n        " + flag, s, count=1)
        if n == 0:
            skipped.append(f"{p}: bloco compileOptions não encontrado (ajuste manualmente)")

    # dependência
    dep = (f'coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:{DESUGAR_VER}")' if kts
           else f"coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:{DESUGAR_VER}'")
    if "desugar_jdk_libs" not in s:
        if re.search(r"^dependencies\s*\{", s, re.M):
            s = re.sub(r"^(dependencies\s*\{)", r"\1\n    " + dep, s, count=1, flags=re.M)
        else:
            s = s.rstrip() + f"\n\ndependencies {{\n    {dep}\n}}\n"

    if s != orig:
        write(p, s, "minSdk 23 + core library desugaring")
    else:
        skipped.append(f"{p}: nada a mudar")


# ---------------------------------------------------------------- iOS Info.plist
PLIST_KEYS = {
    "NSLocationWhenInUseUsageDescription":
        "<string>O app usa sua localização para mostrar à sua família onde você está, somente quando você ativa o compartilhamento.</string>",
    "NSLocationAlwaysAndWhenInUseUsageDescription":
        "<string>Para continuar compartilhando com a tela apagada durante o deslocamento, somente enquanto o compartilhamento está ativo.</string>",
}


def patch_plist(p: Path):
    s = read(p)
    add = ""
    for k, v in PLIST_KEYS.items():
        if k not in s:
            add += f"\t<key>{k}</key>\n\t{v}\n"
    if "UIBackgroundModes" not in s:
        add += "\t<key>UIBackgroundModes</key>\n\t<array>\n\t\t<string>location</string>\n\t</array>\n"
    elif "<string>location</string>" not in s:
        s = re.sub(r"(<key>UIBackgroundModes</key>\s*<array>)", r"\1\n\t\t<string>location</string>", s, count=1)
        add += ""
    if not add and s == read(p):
        skipped.append(f"{p}: já configurado")
        return
    idx = s.rfind("</dict>")
    if idx == -1:
        skipped.append(f"{p}: formato inesperado (ajuste manualmente)")
        return
    write(p, s[:idx] + add + s[idx:], "textos de localização + modo de fundo")


# ---------------------------------------------------------------- iOS Podfile
def patch_podfile(p: Path):
    s = read(p)
    if re.search(r"^platform :ios, '1[3-9]\.", s, re.M):
        skipped.append(f"{p}: plataforma já ≥ 13")
        return
    novo, n = re.subn(r"^#?\s*platform :ios, '[\d.]+'", "platform :ios, '13.0'", s, count=1, flags=re.M)
    if n == 0:
        novo = "platform :ios, '13.0'\n" + s
    write(p, novo, "platform :ios, '13.0'")


def main():
    if not (ROOT / "pubspec.yaml").exists():
        sys.exit("Rode dentro de mobile/ (ou passe o caminho). Antes: flutter create . --platforms=android,ios")
    manifest = ROOT / "android/app/src/main/AndroidManifest.xml"
    gradle = next((g for g in (ROOT / "android/app/build.gradle.kts", ROOT / "android/app/build.gradle") if g.exists()), None)
    plist = ROOT / "ios/Runner/Info.plist"
    podfile = ROOT / "ios/Podfile"

    for f, fn in ((manifest, patch_manifest), (gradle, patch_gradle), (plist, patch_plist), (podfile, patch_podfile)):
        if f is None or not f.exists():
            skipped.append(f"{f}: não encontrado (rode `flutter create .` antes)")
        else:
            fn(f)

    print("Alterado:")
    for d in done:
        print("  ✔", d)
    print("Sem alteração / atenção:")
    for s in skipped:
        print("  -", s)
    print("\nFalta no Xcode: Runner > Signing & Capabilities > + Push Notifications e Background Modes (Location updates).")


if __name__ == "__main__":
    main()
