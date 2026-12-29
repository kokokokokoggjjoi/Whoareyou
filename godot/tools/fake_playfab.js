// A pretend PlayFab for tests: node tools/fake_playfab.js. PORT says where, RATE=n makes its two minutes n times shorter.
// It has only what playfab.gd and online.gd use, and turns down whatever the real one's documentation says it would:
// https://github.com/PlayFab/NodeSDK (PlayFabMultiplayer.d.ts) and https://learn.microsoft.com/gaming/playfab
const http = require("http"), crypto = require("crypto");
const WINDOW = 120000 / (Number(process.env.RATE) || 1);
const LIMIT = { GetLobby: 12, UpdateLobby: 20, FindLobbies: 12, CreateLobby: 6, JoinLobby: 12 };
const title = process.env.TITLE || "TEST1", lobbies = new Map(), tokens = new Map(), players = new Map(), used = new Map(), log = {};
const no = (code, error, more = {}) => { throw { code, error, ...more }; };
const bytes = (o) => Object.values(o || {}).reduce((n, v) => n + Buffer.byteLength(String(v)), 0);

function pairs(o, what, total, each, key) {
  if (o === undefined || o === null) return;
  if (typeof o !== "object") no(400, "InvalidParams", { errorMessage: what });
  const all = Object.entries(o);
  if (all.length > 30) no(400, "InvalidParams", { errorMessage: what + " has too many keys" });
  for (const [k, v] of all) {
    if (typeof v !== "string") no(400, "InvalidParams", { errorMessage: `${what}.${k} isn't a string` });
    if (k.length > 30 || (key && !key.test(k))) no(400, "InvalidParams", { errorMessage: `${what} can't have ${k}` });
    if (v.length > each) no(400, "InvalidParams", { errorMessage: `${what}.${k} is too long` });
    if (k.startsWith("number_") && !Number.isFinite(Number(v))) no(400, "InvalidParams", { errorMessage: `${k} isn't a number` });
  }
  if (bytes(o) > total) no(400, "InvalidParams", { errorMessage: what + " is too big" });
}
const search = (o) => pairs(o, "SearchData", 1024, 256, /^(string|number)_key([1-9]|[12]\d|30)$/);
const same = (a, b) => a && b && a.Id === b.Id && a.Type === b.Type;
const find = (id) => lobbies.get(id) || no(404, "LobbyDoesNotExist");
const member = (l, e) => l.Members.find((m) => same(m.MemberEntity, e));

function passes(l, filter, me) {
  if (!filter) return true;
  if (filter.length > 600) no(400, "InvalidParams", { errorMessage: "Filter is too long" });
  return filter.split(" and ").every((part) => {
    const m = /^(\S+) (eq|ne|ge|gt|le|lt) (?:'([^']*)'|(-?[\d.]+))$/.exec(part) || no(400, "InvalidParams", { errorMessage: "Filter: " + part });
    const [, key, op, text, number] = m;
    let have = { "lobby/memberCount": l.Members.length, "lobby/maxMemberCount": l.MaxPlayers, "lobby/memberCountRemaining": l.MaxPlayers - l.Members.length,
      "lobby/membershipLock": l.MembershipLock, "lobby/amOwner": String(same(l.Owner, me)), "lobby/amMember": String(!!member(l, me)) }[key];
    if (have === undefined) {
      if (!/^(string|number)_key\d+$/.test(key)) no(400, "InvalidParams", { errorMessage: "Filter: " + key });
      have = (l.SearchData || {})[key];
      if (have === undefined) return false;
      if (key[0] === "n") have = Number(have);
    }
    if ((typeof have === "string") !== (text !== undefined)) no(400, "InvalidParams", { errorMessage: "Filter: " + part });
    const want = text !== undefined ? text : Number(number);
    return { eq: have === want, ne: have !== want, ge: have >= want, gt: have > want, le: have <= want, lt: have < want }[op];
  });
}

const calls = {
  CreateLobby(q, me) {
    if (!(q.MaxPlayers >= 2 && q.MaxPlayers <= 128)) no(400, "InvalidParams", { errorMessage: "MaxPlayers" });
    if (!same(q.Owner, me) || (q.Members || []).length !== 1 || !same(q.Members[0].MemberEntity, me)) no(400, "InvalidParams", { errorMessage: "Owner or Members" });
    if (typeof q.UseConnections !== "boolean" || typeof q.RestrictInvitesToLobbyOwner !== "boolean") no(400, "InvalidParams", { errorMessage: "UseConnections" });
    if (!q.UseConnections && q.OwnerMigrationPolicy !== "None") no(400, "LobbyBadRequest", { errorMessage: "OwnerMigrationPolicy" });
    search(q.SearchData); pairs(q.LobbyData, "LobbyData", 4096, 1000); pairs(q.Members[0].MemberData, "MemberData", 4096, 1000);
    const l = { LobbyId: crypto.randomUUID(), ConnectionString: crypto.randomBytes(20).toString("base64"), MaxPlayers: q.MaxPlayers, Owner: q.Owner, AccessPolicy: q.AccessPolicy || "Public",
      OwnerMigrationPolicy: "None", MembershipLock: "Unlocked", RestrictInvitesToLobbyOwner: q.RestrictInvitesToLobbyOwner, UseConnections: q.UseConnections, ChangeNumber: 1,
      SearchData: { ...q.SearchData }, LobbyData: { ...q.LobbyData }, Members: [{ MemberEntity: me, MemberData: { ...q.Members[0].MemberData } }] };
    lobbies.set(l.LobbyId, l);
    return { LobbyId: l.LobbyId, ConnectionString: l.ConnectionString };
  },
  FindLobbies(q, me) {
    const size = (q.Pagination || {}).PageSizeRequested ?? 10;
    if (size > 50) no(400, "InvalidParams", { errorMessage: "PageSizeRequested" });
    const all = [...lobbies.values()].filter((l) => l.AccessPolicy === "Public" && !l.UseConnections && passes(l, q.Filter, me)).reverse();
    if (q.OrderBy) {
      const m = /^lobby\/memberCount (asc|desc)$/.exec(q.OrderBy) || no(400, "InvalidParams", { errorMessage: "OrderBy" });
      all.sort((a, b) => (a.Members.length - b.Members.length) * (m[1] === "asc" ? 1 : -1));
    }
    return { Pagination: { TotalMatchedLobbyCount: all.length }, Lobbies: all.slice(0, size).map((l) => ({ LobbyId: l.LobbyId, ConnectionString: l.ConnectionString, CurrentPlayers: l.Members.length,
      MaxPlayers: l.MaxPlayers, MembershipLock: l.MembershipLock, Owner: l.Owner, SearchData: l.SearchData })) };
  },
  JoinLobby(q, me) {
    const l = [...lobbies.values()].find((x) => x.ConnectionString === q.ConnectionString) || no(404, "LobbyDoesNotExist");
    if (!same(q.MemberEntity, me)) no(403, "NotAuthorized");
    if (member(l, me)) no(400, "LobbyPlayerAlreadyJoined");
    if (l.MembershipLock === "Locked" || l.Members.length >= l.MaxPlayers) no(400, "LobbyNotJoinable");
    pairs(q.MemberData, "MemberData", 4096, 1000);
    l.Members.push({ MemberEntity: me, MemberData: { ...q.MemberData } });
    l.ChangeNumber++;
    return { LobbyId: l.LobbyId };
  },
  GetLobby(q, me) {
    const l = find(q.LobbyId);
    if (!member(l, me)) no(403, "LobbyPlayerNotPresent");
    return { Lobby: l };
  },
  UpdateLobby(q, me) {
    const l = find(q.LobbyId);
    if (!member(l, me)) no(403, "LobbyPlayerNotPresent");
    const owner = ["LobbyData", "LobbyDataToDelete", "SearchData", "SearchDataToDelete", "MembershipLock", "AccessPolicy", "MaxPlayers"].some((k) => q[k] !== undefined);
    if (owner && !same(l.Owner, me)) no(403, "LobbyMemberIsNotOwner");
    const put = (now, more, less) => {
      if ((less || []).some((k) => more && k in more)) no(400, "InvalidParams", { errorMessage: "set and deleted at once" });
      const out = { ...now, ...more };
      for (const k of less || []) delete out[k];
      return out;
    };
    const lobbyData = put(l.LobbyData, q.LobbyData, q.LobbyDataToDelete), searchData = put(l.SearchData, q.SearchData, q.SearchDataToDelete);
    pairs(lobbyData, "LobbyData", 4096, 4096); search(searchData);
    if (q.MemberData || q.MemberDataToDelete) {
      if (!same(q.MemberEntity, me)) no(400, "InvalidParams", { errorMessage: "MemberEntity" });
      const data = put(member(l, me).MemberData, q.MemberData, q.MemberDataToDelete);
      pairs(data, "MemberData", 4096, 1000);
      member(l, me).MemberData = data;
    }
    l.LobbyData = lobbyData; l.SearchData = searchData;
    if (q.MembershipLock) l.MembershipLock = q.MembershipLock;
    l.ChangeNumber++;
    return { LobbyId: l.LobbyId };
  },
  LeaveLobby(q, me) {
    const l = find(q.LobbyId);
    if (!same(q.MemberEntity, me)) no(403, "NotAuthorized");
    if (!member(l, me)) no(400, "LobbyPlayerNotPresent");
    l.Members = l.Members.filter((m) => !same(m.MemberEntity, me));
    if (same(l.Owner, me)) l.Owner = null;
    if (!l.Members.length) lobbies.delete(l.LobbyId);
    return {};
  },
  RemoveMember(q, me) {
    const l = find(q.LobbyId);
    if (!same(l.Owner, me)) no(403, "LobbyMemberIsNotOwner");
    if (typeof q.PreventRejoin !== "boolean") no(400, "InvalidParams", { errorMessage: "PreventRejoin" });
    if (!member(l, q.MemberEntity)) no(400, "LobbyPlayerNotPresent");
    l.Members = l.Members.filter((m) => !same(m.MemberEntity, q.MemberEntity));
    return {};
  },
};

function answer(path, q, token) {
  if (path === "/Client/LoginWithCustomID") {
    if (q.TitleId !== title) no(400, "InvalidTitleId");
    if (process.env.NO_SIGNUPS && !players.has(q.CustomId)) no(403, "PlayerCreationDisabled");
    if (!q.CustomId || q.CustomId.length > 100) no(400, "InvalidParams");
    if (!players.has(q.CustomId)) { if (!q.CreateAccount) no(400, "AccountNotFound"); players.set(q.CustomId, crypto.randomBytes(8).toString("hex").toUpperCase()); }
    const Entity = { Id: players.get(q.CustomId), Type: "title_player_account", TypeString: "title_player_account" }, EntityToken = crypto.randomBytes(60).toString("base64");
    tokens.set(EntityToken, { Id: Entity.Id, Type: Entity.Type });
    return { PlayFabId: Entity.Id, NewlyCreated: true, SessionTicket: "x", EntityToken: { EntityToken, Entity, TokenExpiration: new Date(Date.now() + 86400000).toISOString() } };
  }
  const name = path.replace("/Lobby/", "");
  if (!Object.hasOwn(calls, name)) no(404, "NotFound");
  const me = tokens.get(token) || no(401, "NotAuthenticated");
  const slot = me.Id + name, now = Date.now(), w = used.get(slot);
  if (!w || now > w.ends) used.set(slot, { ends: now + WINDOW, n: 1 });
  else if (++w.n > (LIMIT[name] || 1000)) log["slow down"] = 1, no(429, "APIClientRequestRateLimitExceeded", { errorCode: 1199, retryAfterSeconds: Math.ceil((w.ends - now) / 1000) });
  log[name] = (log[name] || 0) + 1;
  return calls[name](q, me);
}

http.createServer((req, res) => {
  let body = "";
  req.on("data", (d) => (body += d));
  req.on("end", () => {
    if (req.url === "/say") return res.end(JSON.stringify({ lobbies: [...lobbies.values()], log }));
    if (req.url === "/forget") { lobbies.clear(); return res.end("{}"); }        // for tests: every room vanishes
    if (req.url === "/expire") { tokens.clear(); return res.end("{}"); }         // and everyone's day is up
    let code = 200, out;
    try { out = { code: 200, status: "OK", data: answer(req.url.split("?")[0], JSON.parse(body || "{}"), req.headers["x-entitytoken"]) }; }
    catch (e) {
      if (!e.code) throw e;
      code = e.code;
      out = { status: http.STATUS_CODES[code].replace(/ /g, ""), errorCode: 1, errorMessage: e.error, ...e };
      console.log("NO", req.url, JSON.stringify(e));
    }
    setTimeout(() => { res.writeHead(code, { "Content-Type": "application/json", ...(code === 429 ? { "Retry-After": out.retryAfterSeconds } : {}) }); res.end(JSON.stringify(out)); }, 60);
  });
}).listen(Number(process.env.PORT) || 18090, process.env.HOST || "127.0.0.1", () => console.log("pretending to be PlayFab"));
