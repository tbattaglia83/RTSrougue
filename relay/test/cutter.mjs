// A bad internet connection, for testing. It sits between the game and a relay on this PC.
//
//   node cutter.mjs [relay port] [first port]
//
// It opens three lines, on the first port (default 8801) and the two after it: use one for each copy of
// the game. Then disturb them from another window, with line 0, 1, 2 or all:
//
//   curl "localhost:8800/cut?line=1&down=5"          cuts the line and lets nothing through for 5 seconds
//   curl "localhost:8800/stall?line=1&down=20"       the line goes silent but looks open, like lost wifi
//   curl "localhost:8800/lag?line=1&ms=60&jitter=40" everything takes 60 to 100 ms longer, each way
//
// The control port is one below the first line's.
import http from "node:http";
import net from "node:net";

const relayPort = Number(process.argv[2] ?? 8787);
const first = Number(process.argv[3] ?? 8801);
const lines = [0, 1, 2].map(() => ({ open: new Set(), downUntil: 0, ms: 0, jitter: 0 }));

lines.forEach((line, i) => {
	net.createServer((game) => {
		if (Date.now() < line.downUntil) return game.destroy();
		const relay = net.connect(relayPort, "127.0.0.1");
		game.setNoDelay(true);
		relay.setNoDelay(true);
		const pair = { game, relay, stalled: false };
		line.open.add(pair);
		// Late, but never out of order, as on a real line. The end of the connection comes last, after all that was sent.
		const pass = (from, to) => {
			let last = 0;
			const queue = [];   // two timers can go off in the wrong order, so each one does whatever is next
			const later = (what) => {
				const now = performance.now();
				last = Math.max(last, now + line.ms + Math.random() * line.jitter);
				queue.push(what);
				const next = () => {
					const first = queue.shift();
					// A stalled line doesn't say that it ended either
					if (!pair.stalled && !to.destroyed) first();
				};
				if (last <= now && queue.length === 1) next();
				else setTimeout(next, Math.max(0, last - now));
			};
			from.on("data", (d) => pair.stalled || later(() => to.write(d)));
			from.on("close", () => later(() => {
				to.end();
				line.open.delete(pair);
			})).on("error", () => {});
		};
		pass(game, relay);
		pass(relay, game);
	}).listen(first + i, "127.0.0.1");
});

http.createServer((ask, answer) => {
	const url = new URL(ask.url, "http://localhost");
	const number = (name) => Number(url.searchParams.get(name) ?? 0);
	const which = url.searchParams.get("line") ?? "all";
	for (const line of which === "all" ? lines : [lines[Number(which)]]) {
		if (url.pathname === "/lag") {
			line.ms = number("ms");
			line.jitter = number("jitter");
			continue;
		}
		line.downUntil = Date.now() + number("down") * 1000;
		for (const pair of [...line.open]) {
			if (url.pathname === "/stall") pair.stalled = true;
			else {
				pair.stalled = false;
				pair.game.destroy();
				pair.relay.destroy();
				line.open.delete(pair);
			}
		}
	}
	answer.end("ok\n");
}).listen(first - 1, "127.0.0.1");
