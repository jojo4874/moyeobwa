# 모여봐

팀플 회의처럼 여러 사람의 일정을 맞춰야 할 때, 팀원들이 입력한 일정을 바탕으로
조건에 맞는 모임 시간을 우선순위별로 추천해 주는 Flutter 앱입니다.

> 현재는 **UI 완성 단계**로, 데이터는 메모리(목업)에 저장됩니다.
> Firebase 연동은 `lib/data/app_store.dart` 내부만 교체하면 되도록 구성했습니다.

## 주요 기능

| 기능 | 화면 |
| --- | --- |
| 일정 등록/수정/삭제, 일정별 공개·비공개 | `calendar_screen`, `schedule_edit_screen` |
| 일정 일괄 등록 (매주 반복 시간표 / 여러 날짜 선택) | `bulk_schedule_screen` |
| 팀 생성 + 6자리 참여 코드, 코드로 참여 | `team_screen`, `team_actions` |
| 팀원 일정 확인 (비공개는 "비공개 일정"으로 표시) + 모두 가능한 시간 | `team_schedule_screen` |
| 조건 설정: 날짜 범위·요일·시간 범위·최소 모임 시간·완충 시간 | `meeting_setting_screen` |
| 우선순위 추천 + 2순위 이하 불참자 표시 | `meeting_result_screen` |
| 시작 시간/길이 조정 후 확정, 다시 조율, 취소 | `meeting_confirm_screen`, `confirmed_meetings_screen` |

### 추천 우선순위
1. **1순위** – 모든 팀원이 가능한 시간
2. **2순위** – 정확히 1명만 불가능한 시간 (누가 불가한지 표시)
3. **3순위** – 1·2순위를 제외하고 참석 인원이 많은 순 → 긴 순 → 빠른 순 상위 5개

완충 시간을 설정하면 각 일정의 앞뒤로 n분까지 일정이 있는 것으로 간주합니다.
비공개 일정도 시간 자체는 추천 계산에 반영되며, 팀원이 다른 팀에서 확정한 모임도 바쁜 시간으로 계산됩니다.

## 폴더 구조

```
lib/
├─ main.dart                      앱 진입점, 하단 탭
├─ models/                        AppUser, Schedule, Team, MeetingCondition, ConfirmedMeeting (toMap/fromMap 포함)
├─ data/app_store.dart            데이터 저장소 (현재 목업, 추후 Firestore로 교체)
├─ services/recommendation_engine.dart  추천 알고리즘 (순수 Dart, 단위 테스트 있음)
├─ utils/date_utils.dart          날짜/시간 포맷
├─ widgets/                       공용 위젯, 타임라인
└─ screens/                       화면
test/recommendation_engine_test.dart
```

## 데모 데이터
- 내 팀: `2학년 프로젝트 팀` (참여 코드 `123456`)
- 참여 테스트용 팀: `캡스톤 디자인 팀` (참여 코드 **`246810`**)
- 마이페이지 → "데모 데이터 초기화"로 처음 상태로 되돌릴 수 있습니다.

## 실행 / 테스트

```bash
flutter pub get
flutter run
flutter test
```

## Firebase 연동 계획 (권장 Firestore 구조)

```
users/{uid}                    AppUser
users/{uid}/schedules/{id}     Schedule
teams/{teamId}                 Team  (inviteCode 필드로 참여 코드 조회, memberIds 배열)
teams/{teamId}/meetings/{id}   ConfirmedMeeting
```

- `AppStore`의 각 메서드를 Firestore 읽기/쓰기로 교체하고, 스트림 구독 시 `notifyListeners()` 호출
- 참여 코드 중복 방지는 트랜잭션 또는 `inviteCodes/{code}` 문서로 처리
- 보안 규칙: 일정은 본인만 쓰기, 같은 팀원만 읽기 / 비공개 일정 제목은 서버에서 숨기는 방식 고려
