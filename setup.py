"""Run AFTER `flutter create` and `flutter pub get`. Patches Android files."""
import glob, os, re, sys

# 1) Android permissions
m = 'android/app/src/main/AndroidManifest.xml'
s = open(m).read()
perms = """    <uses-permission android:name="android.permission.BLUETOOTH"/>
    <uses-permission android:name="android.permission.BLUETOOTH_ADMIN"/>
    <uses-permission android:name="android.permission.BLUETOOTH_CONNECT"/>
    <uses-permission android:name="android.permission.BLUETOOTH_SCAN"/>
    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>
"""
if 'BLUETOOTH_CONNECT' not in s:
    s = s.replace('<application', perms + '    <application', 1)
    open(m, 'w').write(s)
    print('Manifest patched')

# 2) flutter_bluetooth_serial is old: add namespace / newer compileSdk for modern Gradle
for g in glob.glob(os.path.expanduser('~/.pub-cache/hosted/pub.dev/flutter_bluetooth_serial-*/android/build.gradle')) + \
         glob.glob(os.path.join(os.environ.get('PUB_CACHE', ''), 'hosted/pub.dev/flutter_bluetooth_serial-*/android/build.gradle')):
    t = open(g).read()
    if 'namespace' not in t:
        t = re.sub(r'android\s*\{', 'android {\n    namespace "io.github.edufolly.flutterbluetoothserial"', t, 1)
    t = re.sub(r'compileSdkVersion\s+\d+', 'compileSdkVersion 34', t)
    open(g, 'w').write(t)
    mf = os.path.join(os.path.dirname(g), 'src/main/AndroidManifest.xml')
    if os.path.exists(mf):
        x = open(mf).read()
        open(mf, 'w').write(re.sub(r'\s+package="[^"]*"', '', x, 1))
    print('Patched', g)
