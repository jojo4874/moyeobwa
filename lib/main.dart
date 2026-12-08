import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'data/app_store.dart';
import 'data/auth_service.dart';
import 'data/firebase_setup.dart';
import 'screens/calendar_screen.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'screens/my_screen.dart';
import 'screens/team_screen.dart';
import 'widgets/common.dart';

/// 어느 화면에서든 스낵바를 띄우기 위한 키 (서버 오류 표시용)
final GlobalKey<ScaffoldMessengerState> rootMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final initError = await initFirebase();
  runApp(MoyeobwaApp(initError: initError));
}

class MoyeobwaApp extends StatelessWidget {
  /// Firebase 초기화 실패 메시지 (성공하면 null)
  final String? initError;

  const MoyeobwaApp({super.key, this.initError});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: rootMessengerKey,
      title: '모여봐',
      locale: const Locale('ko', 'KR'),
      supportedLocales: const [Locale('ko', 'KR')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: AppColors.mainBlue),
        scaffoldBackgroundColor: Colors.white,
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
          surfaceTintColor: Colors.white,
          elevation: 0,
          titleTextStyle: TextStyle(
            color: Colors.black,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      home: initError != null
          ? _SetupErrorScreen(message: initError!)
          : const AuthGate(),
    );
  }
}

/// 로그인 상태에 따라 로그인 화면 / 로딩 / 메인 화면을 보여줌
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  final AppStore _store = AppStore.instance;
  late final StreamSubscription<User?> _authSub;
  late final StreamSubscription<String> _errorSub;
  bool _authKnown = false;
  User? _user;

  @override
  void initState() {
    super.initState();
    _authSub = AuthService.userChanges.listen((user) {
      setState(() {
        _authKnown = true;
        _user = user;
      });
      if (user == null) {
        _store.stop();
      } else {
        _store.start(user);
      }
    });
    _errorSub = _store.errors.listen((message) {
      rootMessengerKey.currentState
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    });
  }

  @override
  void dispose() {
    _authSub.cancel();
    _errorSub.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_authKnown) return const _LoadingScreen();
    if (_user == null) return const LoginScreen();

    return ListenableBuilder(
      listenable: _store,
      builder: (context, _) =>
          _store.isReady ? const MainScreen() : const _LoadingScreen(),
    );
  }
}

class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}

/// Firebase 설정이 안 되어 있을 때 안내 화면
class _SetupErrorScreen extends StatelessWidget {
  final String message;

  const _SetupErrorScreen({required this.message});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.cloud_off, size: 56, color: Colors.grey),
              const SizedBox(height: 16),
              const Text(
                '서버 설정이 필요합니다',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.grey, height: 1.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class MainScreen extends StatefulWidget {
  final int initialIndex;

  const MainScreen({super.key, this.initialIndex = 0});

  /// 하위 화면에서 하단 탭을 바꿀 때 사용
  static void switchTab(BuildContext context, int index) {
    context.findAncestorStateOfType<_MainScreenState>()?._select(index);
  }

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  late int _selectedIndex;

  static const _screens = [
    HomeScreen(),
    CalendarScreen(),
    TeamScreen(),
    MyScreen(),
  ];

  @override
  void initState() {
    super.initState();
    _selectedIndex = widget.initialIndex;
  }

  void _select(int index) => setState(() => _selectedIndex = index);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(child: _screens[_selectedIndex]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: _select,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: '홈',
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            selectedIcon: Icon(Icons.calendar_month),
            label: '내 일정',
          ),
          NavigationDestination(
            icon: Icon(Icons.groups_outlined),
            selectedIcon: Icon(Icons.groups),
            label: '팀',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: '마이',
          ),
        ],
      ),
    );
  }
}
