# Smart Monitor (Flutter)
1. flutter create --org com.smartmonitor --project-name smart_monitor --platforms android .
2. cp pubspec_template.yaml pubspec.yaml   (lib/ stays as is)
3. flutter pub get
4. python3 setup.py
5. flutter run            (phone connected with USB debugging)
6. flutter build apk --release   -> build/app/outputs/flutter-apk/app-release.apk
