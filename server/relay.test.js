import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';
import { WebSocket } from 'ws';
import { relay } from './relay.js';

const quiet = relay({ log: () => {} });
let port;
before(async () => { port = await quiet.listen(0); });
after(() => quiet.close());

// A person with everything they've been sent so far.
function person(where, address = '1.1.1.1') {
  const socket = new WebSocket(`ws://127.0.0.1:${port}/${where}`, { headers: { 'x-forwarded-for': address } });
  const got = [];
  const waiting = [];
  socket.on('message', (data, binary) => {
    const what = binary ? [...data] : data.toString();
    if (waiting.length) waiting.shift()(what);
    else got.push(what);
  });
  const closed = new Promise((done) => socket.on('close', done));
  return { socket, got, closed, next: () => got.length ? Promise.resolve(got.shift()) : new Promise((done) => waiting.push(done)) };
}

test('a room passes messages both ways', async () => {
  const host = person('host?code=111111');
  assert.equal(await host.next(), 'open');
  const a = person('join?code=111111');
  assert.equal(await a.next(), 'open');
  assert.equal(await host.next(), 'came 1');
  const b = person('join?code=111111');
  assert.equal(await b.next(), 'open');
  assert.equal(await host.next(), 'came 2');
  b.socket.send(Buffer.from([7, 8]));
  assert.deepEqual(await host.next(), [2, 7, 8]);
  host.socket.send(Buffer.from([0, 5]));
  assert.deepEqual(await a.next(), [5]);
  assert.deepEqual(await b.next(), [5]);
  host.socket.send(Buffer.from([1, 9]));
  assert.deepEqual(await a.next(), [9]);
  a.socket.close();
  assert.equal(await host.next(), 'left 1');
  host.socket.send('drop 2');
  await b.closed;
  assert.equal(await host.next(), 'left 2');
  assert.deepEqual(b.got, []);
  host.socket.close();
});

test('guests are told when the host goes', async () => {
  const host = person('host?code=222222');
  await host.next();
  const a = person('join?code=222222');
  await a.next();
  host.socket.close();
  assert.equal(await a.next(), 'closed');
  await a.closed;
  assert.equal(quiet.rooms.has('222222'), false);
});

test('codes that are taken, missing or nonsense', async () => {
  const host = person('host?code=333333');
  await host.next();
  assert.equal(await person('host?code=333333').next(), 'taken');
  assert.equal(await person('join?code=444444').next(), 'none');
  assert.equal(await person('join?code=abc').next(), 'none');
  assert.equal(await person('elsewhere?code=333333').next(), 'none');
  host.socket.close();
});

test('a room holds eight', async () => {
  const host = person('host?code=555555');
  await host.next();
  for (let i = 0; i < 7; i++) assert.equal(await person('join?code=555555').next(), 'open');
  assert.equal(await person('join?code=555555').next(), 'full');
  host.socket.close();
});

test('guessing codes gets you nowhere', async () => {
  const host = person('host?code=666666');
  await host.next();
  for (let i = 0; i < 12; i++) assert.equal(await person('join?code=000001', '9.9.9.9').next(), 'none');
  assert.equal(await person('join?code=666666', '9.9.9.9').next(), 'slow');
  assert.equal(await person('join?code=666666', '8.8.8.8').next(), 'open');
  host.socket.close();
});

test('a flood is cut short', async () => {
  const host = person('host?code=777777');
  await host.next();
  const a = person('join?code=777777');
  await a.next();
  await host.next();
  for (let i = 0; i < 3000; i++) a.socket.send(Buffer.from([1]));
  await new Promise((done) => setTimeout(done, 500));
  assert.ok(host.got.length <= 400, `${host.got.length} got through`);
  host.socket.close();
});
