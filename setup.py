from pathlib import Path
import re


def patch_bluetooth_serial() -> None:
    cache_roots = [
        Path.home() / ".pub-cache/hosted/pub.dev",
        Path("/root/.pub-cache/hosted/pub.dev"),
    ]
    for root in cache_roots:
        if not root.exists():
            continue
        for pkg_dir in root.glob("flutter_bluetooth_serial-*"):
            gradle_file = pkg_dir / "android/build.gradle"
            if not gradle_file.exists():
                continue

            content = gradle_file.read_text(encoding="utf-8")
            content = re.sub(r"^\s*jcenter\(\)\s*$", "    mavenCentral()", content, flags=re.MULTILINE)

            if "com.android.library" not in content:
                if "apply plugin: 'kotlin-android'" in content:
                    content = content.replace(
                        "apply plugin: 'kotlin-android'",
                        "apply plugin: 'com.android.library'\napply plugin: 'kotlin-android'",
                        1,
                    )
                elif "id \"kotlin-android\"" in content:
                    content = content.replace(
                        'id "kotlin-android"',
                        'id "com.android.library"\n    id "kotlin-android"',
                        1,
                    )

            if "android {" in content and "namespace " not in content:
                content = re.sub(
                    r"(android\s*\{)",
                    r"\1\n    namespace 'io.github.edufolly.flutterbluetoothserial'",
                    content,
                    count=1,
                )

            gradle_file.write_text(content, encoding="utf-8")


def patch_android_manifest() -> None:
    manifest = Path("android/app/src/main/AndroidManifest.xml")
    if not manifest.exists():
        return

    text = manifest.read_text(encoding="utf-8")
    perms = [
        '<uses-permission android:name="android.permission.INTERNET"/>',
        '<uses-permission android:name="android.permission.BLUETOOTH" android:maxSdkVersion="30"/>',
        '<uses-permission android:name="android.permission.BLUETOOTH_ADMIN" android:maxSdkVersion="30"/>',
        '<uses-permission android:name="android.permission.BLUETOOTH_CONNECT" android:usesPermissionFlags="neverForLocation"/>',
        '<uses-permission android:name="android.permission.BLUETOOTH_SCAN" android:usesPermissionFlags="neverForLocation"/>',
    ]
    for p in perms:
        perm_name = p.split('android:name="')[1].split('"')[0]
        if perm_name not in text:
            text = text.replace("<manifest ", "<manifest ", 1)
            text = text.replace("<application", f"{p}\n    <application", 1)

    if "android:usesCleartextTraffic=" not in text:
        text = text.replace("<application", '<application android:usesCleartextTraffic="true"', 1)

    manifest.write_text(text, encoding="utf-8")


def main() -> None:
    patch_bluetooth_serial()
    patch_android_manifest()
    print("Smart Monitor setup patches applied successfully.")


if __name__ == "__main__":
    main()