#!/usr/bin/env python3
"""Package a compiled .app preserving modes. This is not a signed installable IPA."""
import stat
import plistlib
import zipfile
from pathlib import Path

root = Path(__file__).resolve().parents[1]
app = root / ".build/DerivedData/Build/Products/Release-iphoneos/CellUseDemo.app"
if not app.is_dir():
    raise SystemExit("Compiled CellUseDemo.app not found; run the macOS build first.")
if list(app.glob("*.debug.dylib")):
    raise SystemExit("Debug dylibs are not valid in the distributable IPA; build the Release configuration.")
info = plistlib.loads((app / "Info.plist").read_bytes())
executable_name = info.get("CFBundleExecutable")
if not isinstance(executable_name, str) or not executable_name:
    raise SystemExit("App Info.plist does not declare CFBundleExecutable.")
executable = app / executable_name
if not executable.is_file() or not executable.stat().st_mode & stat.S_IXUSR:
    raise SystemExit(f"App executable is missing or not executable: {executable_name}")
version = info.get("CFBundleShortVersionString")
build = info.get("CFBundleVersion")
if not isinstance(version, str) or not version or not isinstance(build, str) or not build:
    raise SystemExit("App Info.plist is missing its version or build number.")
if info.get("CFBundlePackageType") != "APPL" or info.get("CFBundleDisplayName") != "Skydive":
    raise SystemExit("Built app bundle does not identify itself as the Skydive app.")
# DeviceHub used dlopen, so check the main executable and bundled dynamic libraries.
for binary in [executable, *app.glob("*.dylib")]:
    data = binary.read_bytes()
    if b"AVConference.framework/" in data or b"DHAVConferenceReceiver" in data:
        raise SystemExit(f"Unexpected private AVConference receiver in {binary.name}")
output = root / ".build/cell-use-demo-unsigned.ipa"
with zipfile.ZipFile(output, "w", compression=zipfile.ZIP_DEFLATED) as archive:
    for path in sorted(app.rglob("*")):
        name = "Payload/CellUseDemo.app/" + path.relative_to(app).as_posix()
        if path.is_symlink():
            info = zipfile.ZipInfo(name)
            info.create_system = 3
            info.external_attr = (stat.S_IFLNK | 0o777) << 16
            archive.writestr(info, str(path.readlink()))
        elif path.is_file():
            archive.write(path, name)

with zipfile.ZipFile(output) as archive:
    prefix = "Payload/CellUseDemo.app/"
    info_path = prefix + "Info.plist"
    if info_path not in archive.namelist():
        raise SystemExit("Packaged IPA does not contain the app Info.plist.")
    packaged_info = plistlib.loads(archive.read(info_path))
    packaged_executable = packaged_info.get("CFBundleExecutable")
    if packaged_executable != executable_name:
        raise SystemExit("Packaged app executable does not match the build Info.plist.")
    if packaged_info.get("CFBundlePackageType") != "APPL" or packaged_info.get("CFBundleDisplayName") != "Skydive":
        raise SystemExit("Packaged app does not identify itself as Skydive.")
    executable_path = prefix + packaged_executable
    try:
        executable_entry = archive.getinfo(executable_path)
    except KeyError as error:
        raise SystemExit(f"Packaged IPA is missing its main executable: {packaged_executable}") from error
    executable_mode = executable_entry.external_attr >> 16
    if not executable_mode & stat.S_IXUSR:
        raise SystemExit("Packaged main executable lost its executable permission.")
    if any(name.endswith(".debug.dylib") for name in archive.namelist()):
        raise SystemExit("Packaged IPA unexpectedly contains a debug dylib.")
    bad_entry = archive.testzip()
    if bad_entry:
        raise SystemExit(f"Packaged IPA failed ZIP integrity check at {bad_entry}.")
    if packaged_info.get("CFBundleShortVersionString") != version or packaged_info.get("CFBundleVersion") != build:
        raise SystemExit("Packaged app version does not match the build Info.plist.")

print(f"Verified unsigned IPA: {output.name}, version {version} ({build}), executable {executable_name}.")
