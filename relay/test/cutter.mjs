// A bad internet connection, for testing. It sits between the game and a relay on this PC.
//
//   node cutter.mjs [relay port] [first port]
//
// It opens three lines, on the first port (default 8801) and the two after it: use one for each copy of
// the game. Then cut them from another window, with line 0, 1, 2 or all:
//
//   curl "localhost:8800/cut?line=1&down=5"    cuts the line and lets nothing through for 5 seconds
//   curl "localhost:8800/stall?line=1&down=20" the line goes silent but looks open, like lost wifi
//
// The control port is one below the first line's.
import http from "node:http";
import net from "node:net";

const relayPort = Number(process.argv[2] ?? 8787);
const first = Number(process.argv[3] ?? 8801);
const lines = [0, 1, 2].map(() => ({ open: new Set(), downUntil: 0, stalled: false }));

lines.forEach((line, i) => {
	net.createServer((game) => {
		if (Date.now() < line.downUntil) return game.destroy();
		const relay = net.connect(relayPort, "127.0.0.1");
		const pair = { game, relay, stalled: false };
		line.open.add(pair);
		const end = () => {
			// A stalled line doesn't say that it ended either
			if (pair.stalled) return;
			game.destroy();
			relay.destroy();
			line.open.delete(pair);
		};
		game.on("data", (d) => pair.stalled || relay.write(d));
		relay.on("data", (d) => pair.stalled || game.write(d));
		for (const s of [game, relay]) s.on("close", end).on("error", end);
	}).listen(first + i, "127.0.0.1");
});

http.createServer((ask, answer) => {
	const url = new URL(ask.url, "http://localhost");
	const which = url.searchParams.get("line") ?? "all";
	const down = Number(url.searchParams.get("down") ?? 0) * 1000;
	for (const line of which === "all" ? lines : [lines[Number(which)]]) {
		line.downUntil = Date.now() + down;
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
