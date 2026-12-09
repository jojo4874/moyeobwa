// Firestore 보안 규칙 테스트 (앱이 실제로 하는 쓰기/읽기를 그대로 재현)
// 실행: cd firebase_tests && npm install && npm test
import { readFileSync } from 'node:fs';
import { test, before, after, beforeEach } from 'node:test';
import {
  initializeTestEnvironment, assertSucceeds, assertFails,
} from '@firebase/rules-unit-testing';
import {
  doc, getDoc, getDocs, setDoc, updateDoc, deleteDoc, collection, query, where,
  writeBatch, arrayUnion, arrayRemove, serverTimestamp, orderBy, limit,
} from 'firebase/firestore';

let env;
const TEAM = 'team1';
const CODE = '123456';

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-moyeobwa',
    firestore: { rules: readFileSync('../firestore.rules', 'utf8') },
  });
});
after(async () => env.cleanup());
beforeEach(async () => env.clearFirestore());

const db = (uid) => env.authenticatedContext(uid).firestore();

async function signUp(uid) {
  await assertSucceeds(setDoc(doc(db(uid), 'users', uid), {
    name: uid, hideAllDetails: false, defaultPrivate: false, teamIds: [],
  }));
}

// AppStore.createTeam 과 같은 쓰기
async function createTeam(uid) {
  const d = db(uid);
  const b = writeBatch(d);
  b.set(doc(d, 'teams', TEAM), {
    name: '팀', inviteCode: CODE, ownerId: uid, memberIds: [uid], readyMemberIds: [],
    condition: null, createdAt: new Date().toISOString(),
  });
  b.set(doc(d, 'inviteCodes', CODE), { teamId: TEAM, teamName: '팀' });
  b.update(doc(d, 'users', uid), { teamIds: arrayUnion(TEAM), joiningTeam: TEAM });
  await assertSucceeds(b.commit());
}

// AppStore.joinTeam 과 같은 쓰기
function joinBatch(uid) {
  const d = db(uid);
  const b = writeBatch(d);
  b.update(doc(d, 'teams', TEAM), { memberIds: arrayUnion(uid) });
  b.update(doc(d, 'users', uid), { teamIds: arrayUnion(TEAM), joiningTeam: TEAM });
  return b.commit();
}

async function addSchedule(uid, id, title, isPrivate) {
  const d = db(uid);
  const b = writeBatch(d);
  b.set(doc(d, 'users', uid, 'schedules', id), {
    date: '2030-01-07T00:00:00.000', startMinute: 540, endMinute: 600,
    isPrivate, groupId: null, publicTitle: isPrivate ? null : title,
  });
  b.set(doc(d, 'users', uid, 'titles', id), { title });
  await assertSucceeds(b.commit());
}

test('팀 생성 → 코드로 참여 → 팀원 일정 열람', async () => {
  await signUp('alice');
  await signUp('bob');
  await createTeam('alice');
  await addSchedule('alice', 's1', '병원 예약', true);

  // 참여 전: 볼 수 없음
  await assertFails(getDoc(doc(db('bob'), 'users', 'alice')));
  await assertFails(getDocs(collection(db('bob'), 'users', 'alice', 'schedules')));
  await assertFails(getDoc(doc(db('bob'), 'teams', TEAM)));

  // 참여 코드 조회 후 참여
  const code = await assertSucceeds(getDoc(doc(db('bob'), 'inviteCodes', CODE)));
  if (code.data().teamId !== TEAM) throw new Error('teamId mismatch');
  await assertSucceeds(joinBatch('bob'));

  // 참여 후: 팀, 이름, 일정 시간은 보이지만 제목 원문은 안 보임
  await assertSucceeds(getDoc(doc(db('bob'), 'teams', TEAM)));
  await assertSucceeds(getDocs(query(collection(db('bob'), 'teams'),
    where('memberIds', 'array-contains', 'bob'))));
  await assertSucceeds(getDoc(doc(db('bob'), 'users', 'alice')));
  const s = await assertSucceeds(getDocs(collection(db('bob'), 'users', 'alice', 'schedules')));
  if (s.docs[0].data().publicTitle !== null) throw new Error('private title leaked');
  await assertFails(getDocs(collection(db('bob'), 'users', 'alice', 'titles')));

  // 남의 일정은 수정 불가
  await assertFails(deleteDoc(doc(db('bob'), 'users', 'alice', 'schedules', 's1')));
});

test('공격: 참여하지 않은 팀 id를 teamIds에 넣어 엿보기', async () => {
  await signUp('alice');
  await signUp('eve');
  await createTeam('alice');
  await assertFails(updateDoc(doc(db('eve'), 'users', 'eve'),
    { teamIds: arrayUnion(TEAM), joiningTeam: TEAM }));
  await assertFails(updateDoc(doc(db('eve'), 'users', 'eve'), { teamIds: [TEAM] }));
  await assertFails(getDocs(collection(db('eve'), 'users', 'alice', 'schedules')));
});

test('공격: 다른 사람을 팀에 넣기 / 참여 코드 목록 조회 / 가짜 코드 생성', async () => {
  await signUp('alice');
  await signUp('eve');
  await createTeam('alice');
  await assertFails(updateDoc(doc(db('eve'), 'teams', TEAM),
    { memberIds: arrayUnion('eve', 'mallory') }));
  await assertFails(getDocs(collection(db('eve'), 'inviteCodes')));
  await assertFails(setDoc(doc(db('eve'), 'inviteCodes', '999999'), { teamId: TEAM, teamName: 'x' }));
  await assertFails(setDoc(doc(db('eve'), 'users', 'alice'), { name: 'hacked', teamIds: [] }));
});

// AppStore._addNotifications 와 같은 알림 문서
function notif(from, type = 'memberJoined', extra = {}) {
  return {
    type, teamId: TEAM, teamName: '팀', actorId: from, message: '알림',
    createdAt: serverTimestamp(), read: false, ...extra,
  };
}

test('팀장 권한: 조건 저장·이름 변경·모임 확정은 팀장만', async () => {
  await signUp('alice');
  await signUp('bob');
  await signUp('eve');
  await createTeam('alice');
  await assertSucceeds(joinBatch('bob'));

  await assertFails(updateDoc(doc(db('bob'), 'teams', TEAM), { condition: { minimumDuration: 60 } }));
  await assertSucceeds(updateDoc(doc(db('alice'), 'teams', TEAM), { condition: { minimumDuration: 60 } }));
  await assertFails(updateDoc(doc(db('bob'), 'teams', TEAM), { name: '바꿈' }));
  await assertFails(updateDoc(doc(db('bob'), 'teams', TEAM), { ownerId: 'bob' }));

  const a = db('alice');
  const b = writeBatch(a);
  b.update(doc(a, 'teams', TEAM), { name: '새 이름' });
  b.update(doc(a, 'inviteCodes', CODE), { teamName: '새 이름' });
  await assertSucceeds(b.commit());

  await assertFails(setDoc(doc(db('bob'), 'teams', TEAM, 'meetings', 'm1'), { title: '회의' }));
  await assertSucceeds(setDoc(doc(db('alice'), 'teams', TEAM, 'meetings', 'm1'), { title: '회의' }));
  await assertSucceeds(getDocs(collection(db('bob'), 'teams', TEAM, 'meetings')));
  await assertFails(deleteDoc(doc(db('bob'), 'teams', TEAM, 'meetings', 'm1')));
  await assertFails(getDocs(collection(db('eve'), 'teams', TEAM, 'meetings')));
  await assertFails(setDoc(doc(db('eve'), 'teams', TEAM, 'meetings', 'm2'), { title: 'x' }));
});

test('나가기: 팀장 위임, 나간 뒤 열람 불가, 마지막 팀원은 팀 삭제', async () => {
  await signUp('alice');
  await signUp('bob');
  await createTeam('alice');
  await assertSucceeds(joinBatch('bob'));
  await addSchedule('bob', 's1', '수업', false);

  // 팀장 alice가 나가면서 bob에게 위임
  const a = db('alice');
  let b;
  await assertSucceeds(updateDoc(doc(a, 'teams', TEAM), { readyMemberIds: arrayUnion('alice') }));
  b = writeBatch(a);
  b.update(doc(a, 'teams', TEAM), {
    memberIds: arrayRemove('alice'), readyMemberIds: arrayRemove('alice'), ownerId: 'bob',
  });
  b.update(doc(a, 'users', 'alice'), { teamIds: arrayRemove(TEAM) });
  b.set(doc(collection(a, 'users', 'bob', 'notifications')), notif('alice', 'memberLeft'));
  await assertSucceeds(b.commit());
  const left = await getDocs(collection(db('bob'), 'users', 'bob', 'notifications'));
  if (left.size !== 1) throw new Error('leave notification missing');
  await assertFails(getDocs(collection(db('alice'), 'users', 'bob', 'schedules')));
  await assertFails(getDoc(doc(db('alice'), 'teams', TEAM)));

  // 마지막 팀원 bob: 모임 → 코드/팀 삭제
  await assertSucceeds(setDoc(doc(db('bob'), 'teams', TEAM, 'meetings', 'm1'), { title: '회의' }));
  await assertSucceeds(deleteDoc(doc(db('bob'), 'teams', TEAM, 'meetings', 'm1')));
  const bo = db('bob');
  b = writeBatch(bo);
  b.delete(doc(bo, 'inviteCodes', CODE));
  b.delete(doc(bo, 'teams', TEAM));
  b.update(doc(bo, 'users', 'bob'), { teamIds: arrayRemove(TEAM) });
  await assertSucceeds(b.commit());
});

test('팀원이 남아 있으면 팀 삭제 불가', async () => {
  await signUp('alice');
  await signUp('bob');
  await createTeam('alice');
  await assertSucceeds(joinBatch('bob'));
  await assertFails(deleteDoc(doc(db('alice'), 'teams', TEAM)));
  await assertFails(deleteDoc(doc(db('alice'), 'inviteCodes', CODE)));
});

test('일정 입력 완료: 나 자신만 표시/해제', async () => {
  await signUp('alice');
  await signUp('bob');
  await signUp('eve');
  await createTeam('alice');
  await assertSucceeds(joinBatch('bob'));

  const team = (uid) => doc(db(uid), 'teams', TEAM);
  await assertSucceeds(updateDoc(team('bob'), { readyMemberIds: arrayUnion('bob') }));
  await assertSucceeds(updateDoc(team('bob'), { readyMemberIds: arrayRemove('bob') }));
  await assertFails(updateDoc(team('bob'), { readyMemberIds: arrayUnion('alice') }));
  await assertFails(updateDoc(team('bob'), { readyMemberIds: arrayUnion('bob', 'alice') }));
  await assertFails(updateDoc(team('eve'), { readyMemberIds: arrayUnion('eve') }));
  await assertSucceeds(updateDoc(team('alice'), { readyMemberIds: arrayUnion('alice') }));
  await assertFails(updateDoc(team('bob'), { readyMemberIds: arrayRemove('alice') }));
});

test('알림: 팀원끼리만 보내고 본인만 읽음', async () => {
  await signUp('alice');
  await signUp('bob');
  await signUp('eve');
  await createTeam('alice');
  await assertSucceeds(joinBatch('bob'));

  const inbox = (reader, owner) => collection(db(reader), 'users', owner, 'notifications');
  // 팀원 → 팀원 OK (일괄 전송)
  const a = db('alice');
  const b = writeBatch(a);
  b.set(doc(collection(a, 'users', 'bob', 'notifications'), 'n1'), notif('alice', 'scheduleRequest'));
  await assertSucceeds(b.commit());

  // 외부인 → 팀원 불가, 다른 사람 행세 불가, 이미 읽음/필드 추가 불가
  await assertFails(setDoc(doc(inbox('eve', 'bob'), 'x'), notif('eve')));
  await assertFails(setDoc(doc(inbox('alice', 'bob'), 'x'), notif('bob')));
  await assertFails(setDoc(doc(inbox('alice', 'bob'), 'x'), notif('alice', 'x', { read: true })));
  await assertFails(setDoc(doc(inbox('alice', 'bob'), 'x'), notif('alice', 'x', { hack: 1 })));
  await assertFails(setDoc(doc(inbox('alice', 'eve'), 'x'), notif('alice')));

  // 읽기·읽음 처리·삭제는 본인만
  await assertSucceeds(getDocs(query(inbox('bob', 'bob'), orderBy('createdAt', 'desc'), limit(50))));
  await assertFails(getDocs(inbox('alice', 'bob')));
  await assertFails(updateDoc(doc(inbox('bob', 'bob'), 'n1'), { message: '변조' }));
  await assertSucceeds(updateDoc(doc(inbox('bob', 'bob'), 'n1'), { read: true }));
  await assertFails(deleteDoc(doc(inbox('alice', 'bob'), 'n1')));
  await assertSucceeds(deleteDoc(doc(inbox('bob', 'bob'), 'n1')));
});

test('불가능한 날: 본인만 저장하고 팀원은 읽을 수 있음', async () => {
  await signUp('alice');
  await signUp('bob');
  await createTeam('alice');
  await assertSucceeds(joinBatch('bob'));

  await assertSucceeds(updateDoc(doc(db('alice'), 'users', 'alice'),
    { blockedDays: ['2030-01-07', '2030-01-08'] }));
  const u = await assertSucceeds(getDoc(doc(db('bob'), 'users', 'alice')));
  if (u.data().blockedDays.length !== 2) throw new Error('blockedDays missing');

  // 남의 불가능한 날은 바꿀 수 없음, 목록이 아닌 값도 거부
  await assertFails(updateDoc(doc(db('bob'), 'users', 'alice'), { blockedDays: [] }));
  await assertFails(updateDoc(doc(db('alice'), 'users', 'alice'), { blockedDays: 'x' }));
});
