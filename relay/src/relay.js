// Join codes for RTSRougue.
//
// The host and each guest open a WebSocket out to this relay, so no router has to let anything in.
// Every code is one Room, and a Room only passes messages along: it never reads the game's data.
//
//   /v1/host             opens a room.  The relay answers {"t":"room","code":"BCDFG","key":"..."}
//   /v1/join/BCDFG       joins it.      The relay answers {"t":"in","id":2,"key":"...","host":true}
//
// Anyone whose connection was cut comes back to the same place by showing their key:
//   /v1/host/BCDFG?key=...        answers {"t":"room","code":"BCDFG","back":true}
//   /v1/join/BCDFG?id=2&key=...   answers {"t":"in","id":2,"back":true,"host":true}
//   "host" says whether the host is connected right now.
//
// Text messages are for the relay, binary ones are for the game:
//   host to relay    first byte says which guest (0 for all of them), and is taken off
//   relay to host    first byte says which guest it came from
//   guest to relay   goes to the host only
//   The host is told {"t":"join","id":2} and {"t":"left","id":2}, and can send {"t":"kick","id":2}.
//   When someone is cut off, the others are told {"t":"away"}, then {"t":"back"} (with "id" when it's a guest).
//   Someone leaving for good sends {"t":"bye"} first. "ping" is answered with "pong".

import { DurableObject } from "cloudflare:workers";

// Letters that are hard to mix up when read out loud or typed, with no vowels, so no words
const LETTERS = "BCFGHJKLMNPQRTWX";
const CODE_LENGTH = 5;
const MAX_GUESTS = 2;
const MAX_BYTES = 64 * 1024;
const LAST_ID = 255;
// How long a room waits for its host. The games give up sooner, after a minute.
const HOST_GRACE = 120 * 1000;
// How often a room checks that it is still in use
const CHECK_EVERY = 10 * 60 * 1000;

// Why the relay hung up. The game turns these into words (scripts/net/net.gd).
const NO_ROOM = 4004;
const FULL = 4003;
const HOST_LEFT = 4001;
const KICKED = 4002;
const REPLACED = 4005;
const BAD_MESSAGE = 4000;

function newCode() {
	const picks = crypto.getRandomValues(new Uint8Array(CODE_LENGTH));
	return Array.from(picks, (n) => LETTERS[n % LETTERS.length]).join("");
}

export default {
	async fetch(request, env) {
		const url = new URL(request.url);
		if (url.pathname === "/") return new Response("RTSRougue relay is up.\n");
		if (request.headers.get("Upgrade")?.toLowerCase() !== "websocket") {
			return new Response("Not found\n", { status: 404 });
		}
		const [, v, what, code, ...more] = url.pathname.split("/");
		if (v !== "v1" || more.length) return new Response("Not found\n", { status: 404 });
		if (what === "host" && code === undefined) {
			for (let tries = 0; tries < 5; tries++) {
				const fresh = newCode();
				const room = env.ROOMS.get(env.ROOMS.idFromName(fresh));
				const answer = await room.fetch(`https://room/open/${fresh}`, request);
				if (answer.status !== 409) return answer; // 409: someone is using that code
			}
			return new Response("No free code\n", { status: 503 });
		}
		const known = code?.length === CODE_LENGTH && [...code].every((c) => LETTERS.includes(c));
		if (known && (what === "join" || what === "host")) {
			const room = env.ROOMS.get(env.ROOMS.idFromName(code));
			return room.fetch(`https://room/${what}/${code}${url.search}`, request);
		}
		return new Response("Not found\n", { status: 404 });
	},
};

// Cloudflare may put a quiet Room to sleep and wake it later with its sockets still open, so what it
// must know about a socket is kept on that socket. Cloudflare may also restart a Room, which cuts
// every socket at once. So what is needed to let people back in is in storage, under "room":
//   { code, key, next, guests: { id: key }, away }   away: when the host was cut off, or 0
export class Room extends DurableObject {
	constructor(ctx, env) {
		super(ctx, env);
		// Answered without waking the room
		ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping", "pong"));
	}

	// Sockets of one kind that are still in the room. One that has left can look open for a moment.
	here(kind) {
		return this.ctx
			.getWebSockets(kind)
			.filter((ws) => ws.readyState === WebSocket.OPEN && !ws.deserializeAttachment().gone);
	}

	host() {
		return this.here("host")[0];
	}

	guests() {
		return this.here("guest");
	}

	guest(id) {
		return this.guests().find((ws) => ws.deserializeAttachment().id === id);
	}

	async fetch(request) {
		const url = new URL(request.url);
		const [, what, code] = url.pathname.split("/");
		const saved = await this.ctx.storage.get("room");
		if (what === "open" && (saved || this.host())) return new Response("Taken\n", { status: 409 });

		const [client, server] = Object.values(new WebSocketPair());
		const answer = new Response(null, { status: 101, webSocket: client });
		if (what === "open") await this.open(server, code);
		else if (what === "host") await this.hostBack(server, saved, url.searchParams.get("key"));
		else if (url.searchParams.has("key")) {
			this.guestBack(server, saved, Number(url.searchParams.get("id")), url.searchParams.get("key"));
		} else await this.join(server, saved);
		return answer;
	}

	seat(server, kind, about, hello) {
		this.ctx.acceptWebSocket(server, [kind]);
		server.serializeAttachment(about);
		server.send(JSON.stringify(hello));
	}

	// Lets it in just to say why not: a plain refusal can't carry a reason.
	refuse(server, why) {
		server.accept();
		server.close(why, "");
	}

	async open(server, code) {
		const room = { code, key: crypto.randomUUID(), next: 2, guests: {}, away: 0 };
		await this.ctx.storage.put("room", room);
		await this.ctx.storage.setAlarm(Date.now() + CHECK_EVERY);
		this.seat(server, "host", {}, { t: "room", code, key: room.key });
	}

	async join(server, saved) {
		const host = this.host();
		if (!host || !saved) return this.refuse(server, NO_ROOM);
		// Someone who was cut off still has their place, but not if a friend is at the door: it is most likely
		// the same person, who had to start the game again.
		const empty = Object.keys(saved.guests).map(Number).find((g) => !this.guest(g));
		if (Object.keys(saved.guests).length >= MAX_GUESTS && empty !== undefined) {
			delete saved.guests[empty];
			this.tell(host, { t: "left", id: empty });
		}
		// Ids are never used twice in a room, so a late message can't reach the wrong player.
		if (Object.keys(saved.guests).length >= MAX_GUESTS || saved.next >= LAST_ID) return this.refuse(server, FULL);
		const id = saved.next;
		const key = crypto.randomUUID();
		saved.next += 1;
		saved.guests[id] = key;
		await this.ctx.storage.put("room", saved);
		this.seat(server, "guest", { id }, { t: "in", id, key, host: true });
		this.tell(host, { t: "join", id });
	}

	async hostBack(server, saved, key) {
		if (!saved || saved.key !== key) return this.refuse(server, NO_ROOM);
		this.replace(this.host());
		if (saved.away) {
			saved.away = 0;
			await this.ctx.storage.put("room", saved);
		}
		this.seat(server, "host", {}, { t: "room", code: saved.code, back: true });
		for (const guest of this.guests()) this.tell(guest, { t: "back" });
	}

	guestBack(server, saved, id, key) {
		if (!saved || !saved.guests[id] || saved.guests[id] !== key) return this.refuse(server, NO_ROOM);
		this.replace(this.guest(id));
		const host = this.host();
		this.seat(server, "guest", { id }, { t: "in", id, back: true, host: !!host });
		if (host) this.tell(host, { t: "back", id });
	}

	// The relay can take a while to notice a cut, so the old connection may still look fine.
	replace(old) {
		if (!old) return;
		old.serializeAttachment({ ...old.deserializeAttachment(), gone: true });
		old.close(REPLACED, "");
	}

	tell(ws, what) {
		ws.send(JSON.stringify(what));
	}

	async webSocketMessage(ws, message) {
		const seat = ws.deserializeAttachment();
		if (seat.gone) return;
		const fromHost = seat.id === undefined;
		if (typeof message === "string") return this.asked(ws, seat, fromHost, message);
		if (message.byteLength > MAX_BYTES || message.byteLength === 0) return this.drop(ws, BAD_MESSAGE);
		if (fromHost) {
			const to = new Uint8Array(message, 0, 1)[0];
			const body = message.slice(1);
			for (const guest of to === 0 ? this.guests() : [this.guest(to)]) guest?.send(body);
			return;
		}
		const stamped = new Uint8Array(message.byteLength + 1);
		stamped[0] = seat.id;
		stamped.set(new Uint8Array(message), 1);
		this.host()?.send(stamped);
	}

	async asked(ws, seat, fromHost, message) {
		let ask;
		try {
			ask = message.length <= 200 ? JSON.parse(message) : undefined;
		} catch {
			// Not something a game sends
		}
		if (ask?.t === "kick" && fromHost) {
			const guest = this.guest(ask.id);
			if (guest) await this.drop(guest, KICKED);
			else await this.forget(ask.id);
		} else if (ask?.t === "bye") {
			await this.drop(ws, 1000);
		} else await this.drop(ws, BAD_MESSAGE);
	}

	async webSocketClose(ws, code) {
		await this.cut(ws);
		try {
			ws.close(code >= 3000 ? code : 1000, "");
		} catch {
			// Already closed
		}
	}

	async webSocketError(ws) {
		await this.cut(ws);
	}

	// A connection ended without a goodbye.
	async cut(ws) {
		const seat = ws.deserializeAttachment();
		if (seat.gone) return;
		ws.serializeAttachment({ ...seat, gone: true });
		if (seat.id !== undefined) {
			const host = this.host();
			if (host) this.tell(host, { t: "away", id: seat.id });
			return;
		}
		for (const guest of this.guests()) this.tell(guest, { t: "away" });
		const saved = await this.ctx.storage.get("room");
		if (!saved || this.host()) return;
		saved.away = Date.now();
		await this.ctx.storage.put("room", saved);
		await this.ctx.storage.setAlarm(saved.away + HOST_GRACE);
	}

	async drop(ws, why) {
		ws.close(why, "");
		await this.left(ws);
	}

	// Tells the others that a player has gone for good. Safe to call twice for the same one.
	async left(ws) {
		const seat = ws.deserializeAttachment();
		if (seat.gone) return;
		ws.serializeAttachment({ ...seat, gone: true });
		if (seat.id === undefined) return this.end();
		const host = this.host();
		if (host) this.tell(host, { t: "left", id: seat.id });
		await this.forget(seat.id);
	}

	async forget(id) {
		const saved = await this.ctx.storage.get("room");
		if (!saved?.guests[id]) return;
		delete saved.guests[id];
		await this.ctx.storage.put("room", saved);
	}

	// The host has gone for good, and the room with them.
	async end() {
		for (const ws of this.guests()) {
			ws.serializeAttachment({ ...ws.deserializeAttachment(), gone: true });
			ws.close(HOST_LEFT, "");
		}
		await this.ctx.storage.deleteAlarm();
		await this.ctx.storage.deleteAll();
	}

	async alarm() {
		const saved = await this.ctx.storage.get("room");
		if (!saved) return;
		if (this.host()) return this.ctx.storage.setAlarm(Date.now() + CHECK_EVERY);
		// After a restart nobody was there to note when the host went, so the wait starts now
		if (!saved.away) {
			saved.away = Date.now();
			await this.ctx.storage.put("room", saved);
		}
		const until = saved.away + HOST_GRACE;
		if (Date.now() < until) return this.ctx.storage.setAlarm(until);
		await this.end();
	}
}
