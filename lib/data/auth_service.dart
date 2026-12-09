import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'app_store.dart';
import 'firebase_setup.dart';

/// 구글 로그인 / 로그아웃
///
/// - 웹: 팝업 창으로 로그인
/// - Android / iOS: Firebase가 제공하는 브라우저 로그인 화면 사용
///   (별도 google_sign_in 패키지 없이 동작. Android는 SHA-1 등록 필요)
class AuthService {
  static FirebaseAuth get _auth => FirebaseAuth.instance;

  static Stream<User?> get userChanges => _auth.authStateChanges();

  static Future<void> signInWithGoogle() async {
    final provider = GoogleAuthProvider()
      ..setCustomParameters({'prompt': 'select_account'});

    if (kIsWeb) {
      await _auth.signInWithPopup(provider);
    } else {
      await _auth.signInWithProvider(provider);
    }
  }

  /// 에뮬레이터 전용: 가짜 Google 계정으로 로그인 (여러 사용자 테스트용)
  static Future<void> signInAsTestUser(String name) async {
    assert(useEmulator);
    final id = name.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '_');
    final credential = GoogleAuthProvider.credential(
      idToken: jsonEncode({
        'sub': 'test_$id',
        'email': '$id@example.com',
        'email_verified': true,
        'name': name.trim(),
      }),
    );
    await _auth.signInWithCredential(credential);
  }

  static Future<void> signOut() async {
    await AppStore.instance.stop();
    await _auth.signOut();
  }

  /// 로그인 오류를 사용자용 문구로 변환. 사용자가 취소한 경우 null.
  static String? messageOf(Object e) {
    if (e is FirebaseAuthException) {
      switch (e.code) {
        case 'popup-closed-by-user':
        case 'cancelled-popup-request':
        case 'web-context-canceled':
        case 'canceled':
          return null;
        case 'network-request-failed':
          return '네트워크 연결을 확인해 주세요. (network-request-failed)';
        case 'popup-blocked':
          return '팝업이 차단되었습니다. 브라우저에서 팝업을 허용해 주세요.';
        case 'operation-not-allowed':
          return 'Firebase 콘솔에서 Google 로그인이 활성화되지 않았습니다.';
        default:
          return '로그인에 실패했습니다. (${e.code})';
      }
    }
    debugPrint('로그인 오류: $e');
    return '로그인에 실패했습니다. ($e)';
  }
}
