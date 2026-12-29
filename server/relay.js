// Passes messages between headsets that aren't on the same Wi-Fi.
// It knows nothing about the game: the host opens a room with a code, others join with it, and bytes go back and forth.
//
//   wss://.../host?code=123456    opens a room
//   wss://.../join?code=123456    joins it
//
// The host's packets start with one byte saying who they're for (0 is everyone), and the ones it gets start with who
// they're from. A guest's packets are only what they want to say. Text is the relay itself talking:
//   open, came N, left N, none, full, taken, slow, closed      and from the host: drop N
import { createServer } from 'node:http';
import { fileURLToPath } from 'node:url';
import { WebSocketServer } from 'ws';

const MOST_GUESTS = 7;            // and the host makes 8
const MOST_ROOMS = 200;
const BIGGEST = 64 * 1024;        // bytes in one message
const BACKLOG = 256 * 1024;       // someone this far behind misses packets, and at four times this is let go
const PER_SECOND = 200;           // messages from one person
const WRONG_CODES = 12;           // guesses a minute from one address
const CHECK = 10_000;             // milliseconds between checks that people are still there

export function relay({ log = console.log, check = CHECK } = {}) {
  const rooms = new Map();        // code: { host, guests: Map(number: socket) }
  const guesses = new Map();      // address: wrong codes this minute

  const http = createServer((_, res) => {
    res.writeHead(200, { 'content-type': 'text/plain' });
    res.end(`Monkey War relay. ${rooms.size} rooms open.\n`);
  });
  const server = new WebSocketServer({ server: http, maxPayload: BIGGEST, perMessageDeflate: false });

  const refuse = (socket, why) => {
    socket.send(why);
    socket.close();
  };

  function send(socket, data) {
    if (socket.readyState !== socket.OPEN) return;
    if (socket.bufferedAmount > BACKLOG * 4) socket.terminate();
    else socket.send(data);
  }

  // Too many messages in a second and the rest are dropped.
  function calm(socket) {
    const second = Math.floor(Date.now() / 1000);
    if (socket.second !== second) {
      socket.second = second;
      socket.count = 0;
    }
    return ++socket.count <= PER_SECOND;
  }

  function host(socket, code) {
    if (rooms.has(code)) return refuse(socket, 'taken');
    if (rooms.size >= MOST_ROOMS) return refuse(socket, 'full');
    const room = { host: socket, guests: new Map() };
    rooms.set(code, room);
    socket.send('open');
    log(`room opened, ${rooms.size} open`);

    socket.on('message', (data, binary) => {
      if (!calm(socket)) return;
      if (!binary) {
        const [word, number] = data.toString().split(' ');
        if (word === 'drop') room.guests.get(Number(number))?.close();
        return;
      }
      if (data.length < 2) return;
      const rest = data.subarray(1);
      if (data[0] === 0) for (const guest of room.guests.values()) send(guest, rest);
      else if (room.guests.has(data[0])) send(room.guests.get(data[0]), rest);
    });
    socket.on('close', () => {
      rooms.delete(code);
      for (const guest of room.guests.values()) refuse(guest, 'closed');
      log(`room closed, ${rooms.size} open`);
    });
  }

  function join(socket, code, address) {
    const room = rooms.get(code);
    if (!room) {
      guesses.set(address, (guesses.get(address) ?? 0) + 1);
      return refuse(socket, 'none');
    }
    if (room.guests.size >= MOST_GUESTS) return refuse(socket, 'full');
    let number = 1;
    while (room.guests.has(number)) number++;
    room.guests.set(number, socket);
    socket.send('open');
    send(room.host, `came ${number}`);

    socket.on('message', (data, binary) => {
      if (!binary || data.length === 0 || !calm(socket)) return;
      send(room.host, Buffer.concat([Buffer.from([number]), data]));
    });
    socket.on('close', () => {
      room.guests.delete(number);
      send(room.host, `left ${number}`);
    });
  }

  server.on('connection', (socket, request) => {
    socket.alive = true;
    socket.on('pong', () => { socket.alive = true; });
    socket.on('error', () => socket.terminate());
    const url = new URL(request.url, 'http://relay');
    const code = url.searchParams.get('code') ?? '';
    // Behind a hosting company's front door, everyone seems to come from the same place. It says where they really are.
    const address = String(request.headers['x-forwarded-for'] ?? request.socket.remoteAddress).split(',')[0].trim();
    if (!/^\d{6}$/.test(code)) refuse(socket, 'none');
    else if (url.pathname === '/host') host(socket, code);
    else if (url.pathname !== '/join') refuse(socket, 'none');
    else if ((guesses.get(address) ?? 0) >= WRONG_CODES) refuse(socket, 'slow');
    else join(socket, code, address);
  });

  const pulse = setInterval(() => {
    for (const socket of server.clients) {
      if (!socket.alive) socket.terminate();
      socket.alive = false;
      socket.ping();
    }
  }, check);
  const forget = setInterval(() => guesses.clear(), 60_000);

  return {
    rooms,
    listen: (port) => new Promise((done) => http.listen(port, () => done(http.address().port))),
    close: () => new Promise((done) => {
      clearInterval(pulse);
      clearInterval(forget);
      for (const socket of server.clients) socket.terminate();
      server.close();
      http.close(done);
    }),
  };
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const port = await relay().listen(Number(process.env.PORT ?? 8080));
  console.log(`Monkey War relay on port ${port}`);
}
