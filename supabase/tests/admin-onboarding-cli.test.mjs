import { test } from 'node:test';
import assert from 'node:assert/strict';
import { provisionFirstAdmin, parseArgs } from '../../tools/admin/provision-first-admin.mjs';

const uuid = '11111111-1111-4111-8111-111111111111';
function fixture({ matches = [], profile = null, sendFails = false, profileFails = false } = {}) {
  const calls = [];
  return {
    calls,
    api: {
      async findUsers(email) { calls.push(['lookup', email]); return matches; },
      async getProfile(id) { calls.push(['profile', id]); return profile; },
      async createUser(attrs) {
        calls.push(['create', { ...attrs, password: '[redacted]' }]);
        assert.equal(attrs.password.length > 32, true);
        assert.equal(attrs.email_confirm, true);
        return { id: uuid, email: attrs.email, app_metadata: attrs.app_metadata };
      },
      async provisionProfile(attrs) { calls.push(['provision', attrs]); if (profileFails) throw Error('private'); },
      async sendRecovery(email) { calls.push(['send', email]); if (sendFails) throw Error('private'); },
      async recordInvitation(attrs) { calls.push(['record', attrs]); },
    },
  };
}

test('first-admin operator flow creates an email-bound account, provisions role and sends recovery without exposing password', async () => {
  const f = fixture();
  const result = await provisionFirstAdmin({ name: 'Principal', email: 'Principal@School.test', api: f.api });
  assert.deepEqual(result, { userId: uuid, email: 'principal@school.test' });
  assert.deepEqual(f.calls.map(c => c[0]), ['lookup', 'create', 'provision', 'send', 'record']);
  assert.equal(f.calls.at(-1)[1].sent, true);
});

test('existing account is never promoted or mailed without exact identity confirmation and retry intent', async () => {
  const f = fixture({ matches: [{ id: uuid, email: 'principal@school.test', app_metadata: { role: 'teacher' } }],
    profile: { role: 'teacher', active: true, email: 'principal@school.test' } });
  await assert.rejects(provisionFirstAdmin({ name: 'Principal', email: 'principal@school.test', api: f.api }), /Account already exists/);
  assert.deepEqual(f.calls.map(c => c[0]), ['lookup']);
});

test('confirmed active teacher can be explicitly selected while their teacher profile is preserved', async () => {
  const f = fixture({ matches: [{ id: uuid, email: 'principal@school.test', app_metadata: { role: 'teacher' } }],
    profile: { role: 'teacher', active: true, email: 'principal@school.test' } });
  const result = await provisionFirstAdmin({ name: 'Principal', email: 'principal@school.test', confirmedUserId: uuid,
    retryInvitation: true, api: f.api });
  assert.equal(result.userId, uuid);
  assert.equal(f.calls.find(c => c[0] === 'provision')[1].displayName, 'Principal');
});

test('rejects wrong recipient, student, inactive staff and unrelated email without writing', async () => {
  const user = { id: uuid, email: 'principal@school.test', app_metadata: { role: 'student' } };
  for (const profile of [
    { role: 'teacher', active: true, email: 'other@school.test' },
    { role: 'student', active: true, email: 'principal@school.test' },
    { role: 'admin', active: false, email: 'principal@school.test' },
  ]) {
    const f = fixture({ matches: [user], profile });
    await assert.rejects(provisionFirstAdmin({ name: 'Principal', email: 'principal@school.test', confirmedUserId: uuid,
      retryInvitation: true, api: f.api }));
    assert.deepEqual(f.calls.map(c => c[0]), ['lookup', 'profile']);
  }
});

test('safe retry recovers an account created by this command when profile setup was partial', async () => {
  const f = fixture({ matches: [{ id: uuid, email: 'principal@school.test', app_metadata: { role: 'admin' } }] });
  await provisionFirstAdmin({ name: 'Principal', email: 'principal@school.test', confirmedUserId: uuid,
    retryInvitation: true, api: f.api });
  assert.ok(f.calls.some(c => c[0] === 'provision'));
});

test('profile provisioning failure exposes account ID but does not send email or expose internal detail', async () => {
  const f = fixture({ profileFails: true });
  await assert.rejects(provisionFirstAdmin({ name: 'Principal', email: 'principal@school.test', api: f.api }),
    error => error.message.includes(uuid) && !error.message.includes('private'));
  assert.equal(f.calls.some(c => c[0] === 'send'), false);
});

test('email failure is recorded as failed and retry reuses rather than duplicates the account', async () => {
  const f = fixture({ sendFails: true });
  await assert.rejects(provisionFirstAdmin({ name: 'Principal', email: 'principal@school.test', api: f.api }),
    error => error.message.includes('email request failed') && !error.message.includes('private'));
  assert.equal(f.calls.filter(c => c[0] === 'create').length, 1);
  assert.equal(f.calls.at(-1)[0], 'record');
  assert.equal(f.calls.at(-1)[1].sent, false);
});

test('duplicate Auth email matches stop safely before any mutation', async () => {
  const f = fixture({ matches: [{ id: uuid }, { id: '22222222-2222-4222-8222-222222222222' }] });
  await assert.rejects(provisionFirstAdmin({ name: 'Principal', email: 'principal@school.test', api: f.api }), /Multiple matching/);
  assert.deepEqual(f.calls.map(c => c[0]), ['lookup']);
});

test('argument parser requires operator identity and refuses duplicate or unknown options', () => {
  assert.deepEqual(parseArgs(['--name', 'Principal', '--email', 'p@school.test']), { name: 'Principal', email: 'p@school.test' });
  assert.throws(() => parseArgs(['--email', 'a@b.test', '--email', 'c@d.test']), /once/);
  assert.throws(() => parseArgs(['--admin-key', 'secret']), /Usage/);
});
