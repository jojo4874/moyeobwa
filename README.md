# 모여봐

팀플 회의처럼 여러 사람의 일정을 맞춰야 할 때, 팀원들이 입력한 일정을 바탕으로
조건에 맞는 모임 시간을 우선순위별로 추천해 주는 Flutter 앱입니다.

> 서버: **Firebase** (Google 로그인 + Cloud Firestore 실시간 동기화)

## 주요 기능

| 기능 | 화면 |
| --- | --- |
| 일정 등록/수정/삭제, 일정별 공개·비공개 | `calendar_screen`, `schedule_edit_screen` |
| 일정 일괄 등록 (매주 반복 시간표 / 여러 날짜 선택) | `bulk_schedule_screen` |
| 팀 생성 + 6자리 참여 코드, 코드로 참여 | `team_screen`, `team_actions` |
| 팀원 일정 확인 (비공개는 "비공개 일정"으로 표시) + 모두 가능한 시간 | `team_schedule_screen` |
| 조건 설정: 날짜 범위·요일·시간 범위·최소 모임 시간·완충 시간 | `meeting_setting_screen` |
| 우선순위 추천 + 2순위 이하 불참자 표시 | `meeting_result_screen` |
| 시작 시간/길이 조정 후 확정, 다시 조율, 취소 (**팀장만**) | `meeting_confirm_screen`, `confirmed_meetings_screen` |
| 일정 입력 현황: 팀원별 입력 완료 표시, 팀장의 입력 요청, 미완료 팀원 경고 | `team_detail_screen`, `meeting_result_screen` |
| 앱 안 알림함 (홈 상단 종 아이콘) | `notifications_screen` |

### 팀장 / 팀원 권한
| | 팀장 | 팀원 |
| --- | --- | --- |
| 추천 시간 조회 | O | O |
| 추천 조건 저장 (팀 공유) | O | X (조회만) |
| 모임 확정 · 다시 조율 · 취소 | O | X |
| 팀 이름 변경 | O | X |
| 일정 입력 완료 표시 | O | O |
| 일정 입력 요청 알림 보내기 | O | X |

팀장이 팀을 나가면 남은 팀원 중 한 명에게 팀장이 넘어갑니다.

### 알림
다음 상황에서 관련 팀원의 알림함에 알림이 쌓입니다. (앱을 열었을 때 실시간으로 표시)
- 팀원 참여 / 나감
- 모임 확정 · 변경 · 취소 → 팀원 전체
- 일정 입력 요청 → 입력을 완료하지 않은 팀원
- 일정 입력 완료 → 팀장

> 앱이 꺼져 있을 때 오는 **푸시 알림**은 서버 함수(Cloud Functions)가 필요해 유료(Blaze) 요금제가 있어야 합니다.
> 지금은 무료 요금제로 동작하는 앱 안 알림함 방식입니다.

### 추천 우선순위
1. **1순위** – 모든 팀원이 가능한 시간
2. **2순위** – 정확히 1명만 불가능한 시간 (누가 불가한지 표시)
3. **3순위** – 1·2순위를 제외하고 참석 인원이 많은 순 → 긴 순 → 빠른 순 상위 5개

완충 시간을 설정하면 각 일정의 앞뒤로 n분까지 일정이 있는 것으로 간주합니다.
비공개 일정도 시간 자체는 추천 계산에 반영됩니다. 내가 함께 속한 다른 팀에서 확정된 모임도 해당 팀원의 바쁜 시간으로 계산합니다.

## 폴더 구조

```
lib/
├─ main.dart                      앱 진입점, 로그인 분기(AuthGate), 하단 탭
├─ firebase_options.dart          Firebase 설정 (flutterfire configure 로 생성)
├─ models/                        AppUser, Schedule, Team, MeetingCondition, ConfirmedMeeting, AppNotification
├─ data/
│  ├─ app_store.dart              Firestore 실시간 구독 + 읽기/쓰기 (모든 화면이 사용)
│  ├─ auth_service.dart           구글 로그인 / 로그아웃
│  └─ firebase_setup.dart         Firebase 초기화, 에뮬레이터 연결
├─ services/recommendation_engine.dart  추천 알고리즘 (순수 Dart, 단위 테스트 있음)
├─ utils/ , widgets/ , screens/
firestore.rules                   Firestore 보안 규칙
firebase_tests/                   보안 규칙 테스트 (에뮬레이터)
test/                             추천 알고리즘 테스트
```

## Firestore 구조

```
users/{uid}                     name, hideAllDetails, defaultPrivate, teamIds, blockedDays(종일 불가능한 날)
users/{uid}/schedules/{id}      date, startMinute, endMinute, isPrivate, groupId, publicTitle
users/{uid}/titles/{id}         title  ← 본인만 읽기 가능 (비공개 제목 보호)
users/{uid}/notifications/{id}  type, teamId, teamName, actorId, message, createdAt, read  ← 본인만 읽기
teams/{teamId}                  name, inviteCode, ownerId, memberIds, readyMemberIds, condition, createdAt
teams/{teamId}/meetings/{id}    확정된 모임
inviteCodes/{code}              teamId, teamName  ← 코드를 아는 사람만 조회
```

보안 규칙 요약
- 내 정보·일정은 나만 수정. 같은 팀원만 서로의 이름과 일정 시간을 볼 수 있음
- 비공개 일정의 제목은 `publicTitle`이 비어 있고 원문은 `titles`(본인 전용)에만 저장
- 팀/모임은 팀원만 읽기, 모임 확정·추천 조건·팀 이름 변경은 팀장만, 팀 참여는 "나 자신 추가"만 허용
- 일정 입력 완료는 나 자신만 표시/해제 가능
- 알림은 같은 팀원에게만 보낼 수 있고 보낸 사람을 속일 수 없으며, 받은 사람만 읽기·삭제 가능
- 참여하지 않은 팀 id를 내 정보에 넣어 남의 일정을 엿보는 것도 차단

## Firebase 설정 (처음 한 번)

### 1. Firebase 프로젝트 만들기
1. https://console.firebase.google.com 에서 **프로젝트 추가**
2. **Authentication → 시작하기 → 로그인 방법 → Google** 사용 설정
3. **Firestore Database → 데이터베이스 만들기** (위치: `asia-northeast3 (서울)` 권장, 프로덕션 모드)

### 2. 앱과 연결 (VS Code 터미널)
```bash
npm install -g firebase-tools
firebase login
dart pub global activate flutterfire_cli
flutterfire configure
```
- 1번에서 만든 프로젝트와 사용할 플랫폼(android, ios, web)을 선택하면
  `lib/firebase_options.dart`와 `android/app/google-services.json` 등이 자동으로 생성됩니다.
- Android 패키지 이름은 지금 `com.example.moyeobwa` 입니다. 스토어 배포 예정이면
  **flutterfire configure 전에** 바꾸는 것을 권장합니다.

### 3. 보안 규칙 배포
```bash
firebase use --add
firebase deploy --only firestore:rules
```

### 4. 플랫폼별 구글 로그인 설정
- **Android**: SHA-1, SHA-256 지문을 Firebase 콘솔 → 프로젝트 설정 → Android 앱에 등록
  ```bash
  cd android
  ./gradlew signingReport
  ```
  등록 후 `flutterfire configure`를 한 번 더 실행해 `google-services.json`을 갱신하세요.
- **iOS**: Firebase 콘솔 → 프로젝트 설정 → iOS 앱의 **Encoded App ID**를
  Xcode → Runner → Info → URL Types 에 URL Scheme으로 추가
- **Web**: 별도 설정 없음 (`localhost`는 기본 허용, 배포 도메인은 Authentication → 설정 → 승인된 도메인에 추가)

## 실행 / 테스트

```bash
flutter pub get
flutter run
flutter test
```

### 에뮬레이터로 로컬 테스트 (실제 서버/구글 계정 없이)
```bash
firebase emulators:start --only auth,firestore --project demo-moyeobwa
flutter run -d chrome --dart-define=USE_EMULATOR=true
```
- 로그인 화면에 **"테스트 계정으로 로그인 (에뮬레이터)"** 버튼이 생겨, 이름만 입력해 여러 사용자로 테스트할 수 있습니다.
- Android 에뮬레이터에서는 `--dart-define=EMULATOR_HOST=10.0.2.2`를 함께 지정하세요.

### 보안 규칙 테스트
```bash
cd firebase_tests
npm install
npm test
```
