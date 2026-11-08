#!/usr/bin/env node
/** Trusted operator-only first school administrator provisioning. Never run in a browser or CI. */
import { randomBytes } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const emailPattern = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

export function parseArgs(argv) {
  const values = {};
  for (let i = 0; i < argv.length; i++) {
    const flag = argv[i];
    if (flag === '--retry-invitation') { values.retryInvitation = true; continue; }
    if (!['--name', '--email', '--confirm-existing-user'].includes(flag) || !argv[i + 1] || argv[i + 1].startsWith('--')) {
      throw new Error('Usage: node tools/admin/provision-first-admin.mjs --name "Name" --email person@school.edu [--confirm-existing-user UUID --retry-invitation]');
    }
    const key = ({ '--name': 'name', '--email': 'email', '--confirm-existing-user': 'confirmedUserId' })[flag];
    if (values[key] !== undefined) throw new Error('Each option may be supplied once.');
    values[key] = argv[++i];
  }
  return values;
}

export async function provisionFirstAdmin({ name, email, confirmedUserId, retryInvitation = false, api }) {
  const displayName = typeof name === 'string' ? name.trim() : '';
  const normalizedEmail = typeof email === 'string' ? email.trim().toLowerCase() : '';
  if (!displayName || displayName.length > 100 || !emailPattern.test(normalizedEmail) || normalizedEmail.length > 254) {
    throw new Error('Enter a name (1–100 characters) and valid email address.');
  }
  let user;
  const matches = await api.findUsers(normalizedEmail);
  if (matches.length > 1) throw new Error('Multiple matching Auth accounts exist; stop and resolve the duplicate manually.');
  if (matches.length) {
    user = matches[0];
    if (!confirmedUserId || confirmedUserId !== user.id || !retryInvitation) {
      throw new Error(`Account already exists. Verify the intended recipient, then retry with --confirm-existing-user ${user.id} --retry-invitation.`);
    }
    const profile = await api.getProfile(user.id);
    if (profile) {
      if (!['teacher', 'admin'].includes(profile.role) || profile.active !== true ||
          (profile.email && profile.email.toLowerCase() !== normalizedEmail)) {
        throw new Error('Existing account is not an active, matching staff account; no role or profile changes were made.');
      }
    } else if (user.app_metadata?.role !== 'admin') {
      throw new Error('Existing Auth account has no matching staff profile; no role or profile changes were made.');
    }
  } else {
    if (confirmedUserId || retryInvitation) throw new Error('The confirmed account no longer exists; rerun without the existing-account options.');
    user = await api.createUser({
      email: normalizedEmail,
      email_confirm: true,
      password: randomBytes(48).toString('base64url'),
      app_metadata: { role: 'admin' },
      user_metadata: { display_name: displayName },
    });
  }

  try {
    await api.provisionProfile({ userId: user.id, email: normalizedEmail, displayName });
  } catch {
    throw new Error(`Account ${user.id} exists, but administrator profile setup did not complete. Retry only after verifying the account ID and email.`);
  }
  let sent = true;
  try { await api.sendRecovery(normalizedEmail); }
  catch { sent = false; }
  try { await api.recordInvitation({ userId: user.id, email: normalizedEmail, sent }); }
  catch { throw new Error(`Account ${user.id} is provisioned, but the invitation outcome could not be recorded. Check Auth email logs before retrying.`); }
  if (!sent) throw new Error(`Account ${user.id} is provisioned, but the password setup email request failed. Retry with --confirm-existing-user ${user.id} --retry-invitation.`);
  return { userId: user.id, email: normalizedEmail };
}

function createApi({ baseUrl, publishableKey, serviceRoleKey, adminUrl }) {
  const headers = key => ({ apikey: key, Authorization: `Bearer ${key}`, 'Content-Type': 'application/json' });
  async function request(url, key, options = {}) {
    const response = await fetch(url, {
      ...options,
      signal: AbortSignal.timeout(30000),
      headers: { ...headers(key), ...options.headers },
    });
    if (!response.ok) throw new Error('Supabase operator request failed.');
    if (response.status === 204) return null;
    return response.json();
  }
  return {
    async findUsers(email) {
      const matches = [];
      for (let page = 1; page <= 100; page++) {
        const result = await request(`${baseUrl}/auth/v1/admin/users?page=${page}&per_page=1000`, serviceRoleKey);
        const users = Array.isArray(result?.users) ? result.users : [];
        matches.push(...users.filter(user => user.email?.toLowerCase() === email));
        if (users.length < 1000) return matches;
      }
      throw new Error('Auth account lookup exceeded the safe page limit.');
    },
    async getProfile(userId) {
      const rows = await request(`${baseUrl}/rest/v1/profiles?user_id=eq.${encodeURIComponent(userId)}&select=user_id,role,admin,active,email`, serviceRoleKey);
      if (!Array.isArray(rows) || rows.length > 1) throw new Error('Profile lookup failed.');
      return rows[0] ?? null;
    },
    async createUser(attributes) {
      return request(`${baseUrl}/auth/v1/admin/users`, serviceRoleKey, { method: 'POST', body: JSON.stringify(attributes) });
    },
    async provisionProfile({ userId, email, displayName }) {
      return request(`${baseUrl}/rest/v1/rpc/server_provision_school_admin`, serviceRoleKey, {
        method: 'POST', body: JSON.stringify({ target_user: userId, target_email: email, display_name: displayName }),
      });
    },
    async sendRecovery(email) {
      const url = new URL(`${baseUrl}/auth/v1/recover`);
      url.searchParams.set('redirect_to', adminUrl);
      return request(url, publishableKey, { method: 'POST', body: JSON.stringify({ email }) });
    },
    async recordInvitation({ userId, email, sent }) {
      return request(`${baseUrl}/rest/v1/rpc/server_record_admin_invitation`, serviceRoleKey, {
        method: 'POST', body: JSON.stringify({ target_user: userId, target_email: email, sent }),
      });
    },
  };
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  const publishableKey = process.env.SUPABASE_PUBLISHABLE_KEY;
  const serviceRoleKey = process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!publishableKey || !serviceRoleKey) {
    throw new Error('Set SUPABASE_PUBLISHABLE_KEY and SUPABASE_SERVICE_ROLE_KEY in the trusted operator shell. Never put these in source, arguments, or chat.');
  }
  const config = JSON.parse(await readFile(join(here, '../../supabase/client.local.json'), 'utf8'));
  if (!config.SUPABASE_URL?.startsWith('https://')) throw new Error('Supabase project URL is missing or invalid.');
  const adminUrl = process.env.EDULEARN_ADMIN_URL ?? 'https://edulearn-students-6f82.web.app/admin/';
  const url = new URL(adminUrl);
  if (url.protocol !== 'https:' || url.pathname !== '/admin/' || url.search || url.hash) throw new Error('EDULEARN_ADMIN_URL must be the trusted HTTPS /admin/ portal URL.');
  const result = await provisionFirstAdmin({ ...args, api: createApi({
    baseUrl: config.SUPABASE_URL.replace(/\/$/, ''), publishableKey, serviceRoleKey, adminUrl,
  }) });
  console.log(`Administrator account is provisioned and the password setup email was requested for ${result.email}. Account ID: ${result.userId}.`);
  console.log('No password or invitation token was displayed or saved. The recipient must open the newest email and set their own password.');
}

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) {
  main().catch(error => { console.error(error.message); process.exitCode = 1; });
}
