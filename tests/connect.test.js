const test = require('node:test');
const assert = require('node:assert/strict');
const { initialSnapshot } = require('../lib/connect');

test('startup discovers and saves a changed device address before syncing', async () => {
  const calls = [];
  const result = await initialSnapshot({ address: '192.0.2.10', serial: '5000000' }, {
    discover: async config => { calls.push(['discover', config.serial]); return { address: '192.0.2.20', serial: '5000000' }; },
    saveConfig: config => { calls.push(['save', config.address]); return config; },
    snapshot: async config => { calls.push(['snapshot', config.address]); return { folders: [], documents: [] }; }
  });
  assert.deepEqual(result, { folders: [], documents: [] });
  assert.deepEqual(calls, [['discover', '5000000'], ['save', '192.0.2.20'], ['snapshot', '192.0.2.20']]);
});

test('startup falls back to a saved address when mDNS is unavailable', async () => {
  const result = await initialSnapshot({ address: '192.0.2.10', serial: '5000000' }, {
    discover: async () => { throw new Error('mDNS unavailable'); },
    saveConfig: () => assert.fail('must not save failed discovery'),
    snapshot: async config => ({ address: config.address })
  });
  assert.deepEqual(result, { address: '192.0.2.10' });
});

test('startup reports discovery failure when no saved address exists', async () => {
  await assert.rejects(initialSnapshot({ address: '', serial: '5000000' }, {
    discover: async () => { throw new Error('未发现电子纸'); },
    saveConfig: () => assert.fail(),
    snapshot: () => assert.fail()
  }), /未发现电子纸/);
});
