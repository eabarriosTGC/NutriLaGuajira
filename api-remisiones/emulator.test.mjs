import { test } from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { once } from 'node:events';
import { createApi, settings } from './server.mjs';

test('bandeja institucional y acuse compartido con la app', async t => {
  const project = 'demo-nutrilaguajira';
  const config = settings({ FIREBASE_PROJECT_ID: project, FIREBASE_WEB_API_KEY: 'demo',
    IPS_RECEPTORES_JSON: '{"provisional":"IPS demo"}',
    FIREBASE_AUTH_EMULATOR_HOST: process.env.FIREBASE_AUTH_EMULATOR_HOST,
    FIRESTORE_EMULATOR_HOST: process.env.FIRESTORE_EMULATOR_HOST });
  assert.ok(config.db.startsWith('http://127.0.0.1:'));
  async function account() {
    const r = await fetch(config.auth + '/v1/accounts:signUp?key=demo', {
      method: 'POST', headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ email: randomUUID() + '@example.invalid', password: randomUUID(), returnSecureToken: true }),
    });
    assert.equal(r.status, 200);
    return r.json();
  }
  const [ana, luis, otra] = await Promise.all([account(), account(), account()]);
  config.ips = new Map([[luis.localId, 'IPS A'], [otra.localId, 'IPS B']]);
  const server = createApi(config).listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(() => new Promise(resolve => server.close(resolve)));
  const url = 'http://127.0.0.1:' + server.address().port + '/v1/remisiones';
  const docs = config.db + '/v1/projects/' + project + '/databases/(default)/documents/remisiones';
  const headers = user => ({ authorization: 'Bearer ' + user.idToken, 'content-type': 'application/json' });
  async function seed(receiver) {
    const id = randomUUID();
    const values = { uuid: id, evaluacionUuid: randomUUID(), ninoUuid: randomUUID(), emisorUid: ana.localId,
      receptorUid: receiver.localId, estado: 'PENDIENTE', ninoNombre: 'Caso ficticio', comunidad: 'Comunidad simulada' };
    const fields = Object.fromEntries(Object.entries(values).map(([k, v]) => [k, { stringValue: v }]));
    const r = await fetch(docs + '?documentId=' + id, { method: 'POST', headers: headers(ana), body: JSON.stringify({ fields }) });
    assert.equal(r.status, 200, await r.text());
    return id;
  }
  const ids = [await seed(luis), await seed(luis)].sort();
  await seed(otra);
  const list = async suffix => {
    const r = await fetch(url + suffix, { headers: headers(luis) });
    assert.equal(r.status, 200); return r.json();
  };
  assert.equal((await fetch(url)).status, 401);
  assert.equal((await fetch(url, { headers: headers(ana) })).status, 403);
  const first = await list('?estado=pendiente&limite=1');
  assert.deepEqual(first.remisiones.map(r => r.id), [ids[0]]);
  assert.equal(first.remisiones[0].ninoNombre, undefined);
  const next = await list('?limite=1&despues=' + first.siguiente);
  assert.deepEqual(next.remisiones.map(r => r.id), [ids[1]]);
  assert.equal(next.siguiente, null);
  const ack = user => fetch(url + '/' + ids[0] + '/acuse', { method: 'PUT', headers: headers(user) });
  assert.equal((await ack(otra)).status, 404);
  const responses = await Promise.all([ack(luis), ack(luis)]);
  assert.deepEqual(responses.map(r => r.status), [200, 200]);
  const [a, b] = await Promise.all(responses.map(r => r.json()));
  assert.deepEqual(a, b);
  assert.ok(Date.parse(a.confirmadaEn));
  assert.equal(a.confirmadaPor, luis.localId);
  assert.deepEqual(await (await ack(luis)).json(), a);
  const appDoc = await (await fetch(docs + '/' + ids[0], { headers: headers(ana) })).json();
  assert.equal(appDoc.fields.confirmadaEn.timestampValue, a.confirmadaEn);
  assert.equal(appDoc.fields.estado.stringValue, 'RECIBIDA');
  assert.deepEqual((await list('')).remisiones.map(r => r.id), [ids[1]]);
});
