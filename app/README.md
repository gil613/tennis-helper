# 연남's 테니스봇 앱

Flutter로 만든 웹·Android 앱이다.

- 확인: `flutter analyze`, `flutter test`
- 코트 정보 맞추기: `node tool/update_data.mjs`. `site/courts-data.js`를 고친 뒤, 앱을 빌드하기 전에 쓴다.
- 웹 만들기: `flutter build web` (결과는 `build/web`)
- Android 설치 파일 만들기: `flutter build apk --release --target-platform android-arm,android-arm64` (결과는 `build/app/outputs/flutter-apk/app-release.apk`)
  - APK 안에는 빌드한 폴더의 경로가 남는다. 남에게 줄 파일은 경로에 사용자 이름이 없는 폴더(예: `C:\Users\Public\` 아래)에 `app/`을 복사해서 빌드한다.
- 화면 사진 남기기: `flutter test --dart-define=SHOTS=폴더`
