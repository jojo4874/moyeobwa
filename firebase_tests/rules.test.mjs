// Firestore 보안 규칙 테스트 (앱이 실제로 하는 쓰기/읽기를 그대로 재현)
// 실행: cd firebase_tests && npm install && npm test
import { readFileSync } from 'node:fs';
import { test, before, after, beforeEach } from 'node:test';
import {
  initializeTestEnvironment, assertSucceeds, assertFails,
} from '@firebase/rules-unit-testing';
import {
  doc, getDoc, getDocs, setDoc, updateDoc, deleteDoc, collection, query, where,
  writeBatch, arrayUnion, arrayRemove,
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
    name: '팀', inviteCode: CODE, ownerId: uid, memberIds: [uid],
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

test('팀원 권한: 조건 저장 O, 이름 변경은 팀장만, 모임 확정', async () => {
  await signUp('alice');
  await signUp('bob');
  await signUp('eve');
  await createTeam('alice');
  await assertSucceeds(joinBatch('bob'));

  await assertSucceeds(updateDoc(doc(db('bob'), 'teams', TEAM), { condition: { minimumDuration: 60 } }));
  await assertFails(updateDoc(doc(db('bob'), 'teams', TEAM), { name: '바꿈' }));
  await assertFails(updateDoc(doc(db('bob'), 'teams', TEAM), { ownerId: 'bob' }));

  const a = db('alice');
  const b = writeBatch(a);
  b.update(doc(a, 'teams', TEAM), { name: '새 이름' });
  b.update(doc(a, 'inviteCodes', CODE), { teamName: '새 이름' });
  await assertSucceeds(b.commit());

  await assertSucceeds(setDoc(doc(db('bob'), 'teams', TEAM, 'meetings', 'm1'), { title: '회의' }));
  await assertSucceeds(getDocs(collection(db('alice'), 'teams', TEAM, 'meetings')));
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
  let b = writeBatch(a);
  b.update(doc(a, 'teams', TEAM), { memberIds: arrayRemove('alice'), ownerId: 'bob' });
  b.update(doc(a, 'users', 'alice'), { teamIds: arrayRemove(TEAM) });
  await assertSucceeds(b.commit());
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
