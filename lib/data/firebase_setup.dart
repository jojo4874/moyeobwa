import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../firebase_options.dart';

/// 로컬 Firebase 에뮬레이터 사용 여부
/// 실행 예: flutter run --dart-define=USE_EMULATOR=true
const bool useEmulator = bool.fromEnvironment('USE_EMULATOR');

/// 에뮬레이터 주소 (Android 에뮬레이터에서는 10.0.2.2)
const String emulatorHost = String.fromEnvironment(
  'EMULATOR_HOST',
  defaultValue: 'localhost',
);

/// Firebase 초기화. 실패하면 오류 메시지를 돌려줍니다.
Future<String?> initFirebase() async {
  try {
    if (useEmulator) {
      // 에뮬레이터는 실제 프로젝트 없이 'demo-' 프로젝트로 동작합니다.
      await Firebase.initializeApp(
        options: const FirebaseOptions(
          apiKey: 'demo-api-key',
          appId: '1:000000000000:web:0000000000000000',
          messagingSenderId: '000000000000',
          projectId: 'demo-moyeobwa',
          authDomain: 'demo-moyeobwa.firebaseapp.com',
        ),
      );
      await FirebaseAuth.instance.useAuthEmulator(emulatorHost, 9099);
      FirebaseFirestore.instance.useFirestoreEmulator(emulatorHost, 8080);
    } else {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      if (kIsWeb) {
        // 백신·보안 프로그램, 회사/학교 네트워크가 Firestore의 실시간 연결(스트리밍)을
        // 막으면 '서버에 연결할 수 없습니다(unavailable)'가 뜰 수 있어
        // 더 호환성이 좋은 long-polling 방식으로 연결합니다.
        FirebaseFirestore.instance.settings = const Settings(
          webExperimentalForceLongPolling: true,
        );
      }
    }
    return null;
  } catch (e) {
    debugPrint('Firebase 초기화 실패: $e');
    if (e is UnsupportedError) return e.message;
    return 'Firebase 초기화에 실패했습니다.\n$e';
  }
}
