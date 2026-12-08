// ┌───────────────────────────────────────────────────────────────┐
// │ 이 파일은 임시 파일입니다.                                     │
// │ 프로젝트 폴더에서 아래 명령을 실행하면 실제 설정으로 덮어써집니다. │
// │                                                               │
// │   flutterfire configure                                       │
// │                                                               │
// │ (자세한 순서는 README의 "Firebase 설정" 참고)                    │
// └───────────────────────────────────────────────────────────────┘
// ignore_for_file: type=lint

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    throw UnsupportedError(
      'Firebase 설정이 아직 없습니다. '
      '프로젝트 폴더에서 "flutterfire configure"를 실행해 주세요.',
    );
  }
}
