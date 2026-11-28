// Тесты правил безопасности Firestore (авторизация по ролям).
// Запуск: cd test/rules && npm test   (нужны Java и firebase-tools)
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, it } from 'node:test';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import { deleteDoc, doc, getDoc, setDoc, updateDoc } from 'firebase/firestore';

let env;

const component = {
  name: 'Test CPU',
  brand: 'AMD',
  category: 'cpu',
  price: 100,
  year: 2024,
  model: 'assets/models/cpu.glb',
  description: 'test',
  specs: [{ label: 'Сокет', value: 'AM5' }],
};

// Контексты пользователей с разными ролями
const guest = () =>
  env.authenticatedContext('guest1', { firebase: { sign_in_provider: 'anonymous' } }).firestore();
const user = (uid = 'alice') =>
  env.authenticatedContext(uid, { firebase: { sign_in_provider: 'password' } }).firestore();
const admin = () =>
  env.authenticatedContext('admin1', { firebase: { sign_in_provider: 'password' } }).firestore();
const anon = () => env.unauthenticatedContext().firestore();

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-hardware-explorer',
    firestore: { rules: readFileSync(new URL('../../firestore.rules', import.meta.url), 'utf8') },
  });
});

after(() => env.cleanup());

beforeEach(async () => {
  await env.clearFirestore();
  // Начальные данные записываем в обход правил
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'admins/admin1'), { grantedAt: 1 });
    await setDoc(doc(db, 'components/cpu-1'), component);
    await setDoc(doc(db, 'users/alice'), { favorites: ['cpu-1'] });
  });
});

describe('Каталог (components)', () => {
  it('читать могут все, даже без входа', async () => {
    await assertSucceeds(getDoc(doc(anon(), 'components/cpu-1')));
    await assertSucceeds(getDoc(doc(guest(), 'components/cpu-1')));
  });

  it('гость и пользователь не могут изменять каталог', async () => {
    await assertFails(setDoc(doc(guest(), 'components/x'), component));
    await assertFails(updateDoc(doc(user(), 'components/cpu-1'), { price: 1 }));
    await assertFails(deleteDoc(doc(user(), 'components/cpu-1')));
  });

  it('администратор может создавать, изменять и удалять', async () => {
    await assertSucceeds(setDoc(doc(admin(), 'components/x'), component));
    await assertSucceeds(updateDoc(doc(admin(), 'components/cpu-1'), { price: 1 }));
    await assertSucceeds(deleteDoc(doc(admin(), 'components/cpu-1')));
  });

  it('администратор может добавить корпус (категория case)', async () => {
    await assertSucceeds(setDoc(doc(admin(), 'components/case-x'), { ...component, category: 'case' }));
  });

  it('администратор не может записать некорректные данные', async () => {
    await assertFails(setDoc(doc(admin(), 'components/x'), { ...component, price: -5 }));
    await assertFails(setDoc(doc(admin(), 'components/x'), { ...component, archived: 'yes' }));
    await assertFails(setDoc(doc(admin(), 'components/x'), { ...component, arModel: 'file:///x' }));
    await assertSucceeds(updateDoc(doc(admin(), 'components/cpu-1'), { archived: true }));
    await assertFails(setDoc(doc(admin(), 'components/x'), { ...component, category: 'toaster' }));
  });

  it('анонимный пользователь с документом в admins — не администратор', async () => {
    await env.withSecurityRulesDisabled((ctx) =>
      setDoc(doc(ctx.firestore(), 'admins/guest1'), { grantedAt: 1 }));
    await assertFails(setDoc(doc(guest(), 'components/x'), component));
  });
});

describe('Данные пользователя (users)', () => {
  it('владелец читает и меняет своё избранное', async () => {
    await assertSucceeds(getDoc(doc(user('alice'), 'users/alice')));
    await assertSucceeds(setDoc(doc(user('alice'), 'users/alice'), { favorites: ['a'] }));
  });

  it('гость хранит избранное на устройстве', async () => {
    await assertFails(setDoc(doc(guest(), 'users/guest1'), { favorites: ['a'] }));
  });

  it('чужие данные недоступны', async () => {
    await assertFails(getDoc(doc(user('bob'), 'users/alice')));
    await assertFails(setDoc(doc(user('bob'), 'users/alice'), { favorites: [] }));
    await assertFails(getDoc(doc(admin(), 'users/alice')));
  });

  it('нельзя записать лишние поля (например, роль)', async () => {
    await assertFails(
      setDoc(doc(user('alice'), 'users/alice'), { favorites: [], role: 'admin' }));
  });

  it('владелец может удалить свои данные', async () => {
    await assertSucceeds(deleteDoc(doc(user('alice'), 'users/alice')));
  });
});

describe('Администраторы (admins)', () => {
  it('никто не может выдать себе права администратора', async () => {
    await assertFails(setDoc(doc(user('alice'), 'admins/alice'), { grantedAt: 1 }));
    await assertFails(setDoc(doc(admin(), 'admins/alice'), { grantedAt: 1 }));
  });

  it('пользователь видит только свою запись', async () => {
    await assertSucceeds(getDoc(doc(admin(), 'admins/admin1')));
    await assertFails(getDoc(doc(user('alice'), 'admins/admin1')));
  });
});

describe('Прочие коллекции', () => {
  it('запрещены по умолчанию', async () => {
    await assertFails(setDoc(doc(admin(), 'secrets/x'), { a: 1 }));
    await assertFails(getDoc(doc(user(), 'secrets/x')));
  });
});
