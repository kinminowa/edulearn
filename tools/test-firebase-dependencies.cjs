// Exercise the APIs affected by the narrowly scoped dependency overrides.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const { createRequire } = require('node:module');
const root = path.resolve(__dirname, '..');

for (const directory of ['firebase/functions', 'apps/student_app/firebase/functions']) {
  const manifest = JSON.parse(fs.readFileSync(path.join(root, directory, 'package-lock.json')));
  for (const [location, entry] of Object.entries(manifest.packages)) {
    if (!location.endsWith('node_modules/gaxios') || entry.version !== '6.7.1') continue;
    test(`${directory}: gaxios multipart works with the patched CommonJS uuid`, async () => {
      let received;
      const server = http.createServer(async (request, response) => {
        const chunks = [];
        for await (const chunk of request) chunks.push(chunk);
        received = { type: request.headers['content-type'], body: Buffer.concat(chunks).toString() };
        response.setHeader('Content-Type', 'application/json');
        response.end(JSON.stringify({ ok: true }));
      });
      await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
      try {
        const { Gaxios } = require(path.join(root, directory, location));
        const response = await new Gaxios().request({
          url: `http://127.0.0.1:${server.address().port}/multipart`, method: 'POST',
          multipart: [{ headers: { 'Content-Type': 'text/plain' }, content: 'synthetic acceptance payload' }],
          responseType: 'json', timeout: 5000, noProxy: ['127.0.0.1'],
        });
        assert.equal(response.data.ok, true);
        const boundary = received.type.match(/boundary=([0-9a-f-]{36})$/)?.[1];
        assert.ok(boundary, 'multipart boundary is a UUID');
        assert.ok(received.body.startsWith(`--${boundary}\r\n`));
        assert.ok(received.body.includes('synthetic acceptance payload'));
        assert.ok(received.body.endsWith(`--${boundary}--`));
      } finally {
        await new Promise(resolve => server.close(resolve));
      }
    });
  }
}

test('Firebase CLI PubSub override creates a topic, receives and acknowledges a message', {
  skip: !process.env.PUBSUB_EMULATOR_HOST,
  timeout: 30000,
}, async () => {
  const cliRequire = createRequire(path.join(root, 'apps/student_app/firebase/functions/node_modules/firebase-tools/package.json'));
  const { PubSub } = cliRequire('@google-cloud/pubsub');
  const client = new PubSub({ projectId: 'demo-edulearn', apiEndpoint: process.env.PUBSUB_EMULATOR_HOST });
  const topic = client.topic(`acceptance-${Date.now()}`);
  let subscription;
  try {
    await topic.create();
    [subscription] = await topic.createSubscription(`${topic.name.split('/').at(-1)}-sub`);
    const delivered = new Promise((resolve, reject) => {
      subscription.once('error', reject);
      subscription.once('message', message => { message.ack(); resolve(message.data.toString()); });
    });
    await topic.publishMessage({ data: Buffer.from('synthetic pubsub acceptance') });
    assert.equal(await delivered, 'synthetic pubsub acceptance');
  } finally {
    if (subscription) { await subscription.close(); await subscription.delete(); }
    await topic.delete();
    await client.close();
  }
});
