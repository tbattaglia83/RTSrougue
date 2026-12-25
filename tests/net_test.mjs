// Tests online play on this PC: a relay, a bad connection, and up to three headless copies of the game.
//
//   node tests/net_test.mjs [play] [cases] [cut]      all of them if none is named
//
// play: three copies of the real game. With SHOTS=C:/some/folder they run in windows (off the screen) and leave
// pictures of the same moment there.   cases: joining and leaving.   cut: nothing is lost on a bad line.
// GODOT is the path to Godot 4.8. WRANGLER is the path to wrangler/bin/wrangler.js, if npm's cache has none.
// RELAY=wss://... runs only `play`, through that relay on the internet and without the bad connection.
// It uses ports 8787 and 8800 to 8803, and stops only what it started.
import { spawn, spawnSync } from "node:child_process";
import { copyFileSync, existsSync, mkdtempSync, readdirSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const godot = process.env.GODOT ?? "godot";
const shots = process.env.SHOTS;
const online = process.env.RELAY;
const dir = mkdtempSync(path.join(tmpdir(), "nettest-")).replaceAll("\\", "/");
const wait = (secs) => new Promise((done) => setTimeout(done, secs * 1000));
const started = [];
let bad = 0;

function run(what, args, options = {}) {
	const p = spawn(what, args, { cwd: root, stdio: ["ignore", "pipe", "pipe"], ...options });
	p.text = "";
	for (const s of [p.stdout, p.stderr]) s.on("data", (d) => (p.text += d));
	p.over = new Promise((done) => p.on("close", done).on("error", done));
	started.push(p);
	return p;
}

function stopAll() {
	for (const p of started) {
		if (p.exitCode !== null || !p.pid) continue;
		// wrangler starts a program of its own, so the whole tree has to go
		if (process.platform === "win32") spawnSync("taskkill", ["/T", "/F", "/PID", String(p.pid)]);
		else p.kill();
	}
}

function findWrangler() {
	if (process.env.WRANGLER) return process.env.WRANGLER;
	const cache = spawnSync("npm config get cache", { shell: true, encoding: "utf8" }).stdout.trim();
	const npx = path.join(cache, "_npx");
	for (const d of existsSync(npx) ? readdirSync(npx) : []) {
		const p = path.join(npx, d, "node_modules/wrangler/bin/wrangler.js");
		if (existsSync(p)) return p;
	}
	throw new Error("wrangler isn't here yet. Run this once in relay/: npx wrangler --version");
}

const game = (scene, ...args) => run(godot, ["--headless", "--path", ".", `res://tests/${scene}.tscn`, "--", "--port=0", ...args]);
const bother = async (how) => online || fetch(`http://127.0.0.1:8800/${how}`);

function say(ok, what) {
	console.log(`${ok ? "ok  " : "FAIL"} ${what}`);
	if (!ok) bad++;
}

function complaints(p) {
	return p.text.split("\n").filter((l) => /SCRIPT ERROR|ERROR:|Parse Error|FAIL/.test(l));
}

async function alone(scene, ...args) {
	await bother("cut?line=all&down=0"); // the test before may have left a line down
	await bother("lag?line=all&ms=0&jitter=0");
	const p = game(scene, ...args);
	const code = await p.over;
	console.log(p.text.split("\n").filter((l) => /^\[C|^   /.test(l)).join("\n"));
	say(code === 0 && !/SCRIPT ERROR/.test(p.text), `${scene} ended with ${code}`);
	for (const l of complaints(p).slice(0, 10)) console.log("     ", l);
}

// Three copies play stage 1, lift off, land on stage 2 and lose. On the way: slow and uneven lines for both guests,
// a pause, a cut, a guest who leaves and comes back, and a guest whose game crashes and is started again.
async function play() {
	await bother("cut?line=all&down=0");
	const copy = (who, i, ...more) =>
		run(godot, [...(shots ? ["--position", `${9000 + i * 100},9000`, "--audio-driver", "Dummy"] : ["--headless"]), "--path", ".", "res://tests/coop_test.tscn", "--",
			"--port=0", `--relay=${online ?? `ws://127.0.0.1:${8801 + i}`}`, `--name=${who}`, `--out=${who}`, `--dir=${dir}`, `--role=${i ? "guest" : "host"}`,
			...(shots ? ["--shots"] : []), ...more]);
	const heard = async (p, what, secs = 60) => {
		for (let i = 0; !p.text.includes(what); i++) {
			if (i > secs * 10 || p.exitCode !== null) throw new Error(`never came: ${what}\n${p.text.slice(-1500)}`);
			await wait(0.1);
		}
	};
	const host = copy("Tim", 0);
	const ana = copy("Ana", 1);
	let ben = copy("Ben", 2);
	await heard(host, "host at 12");
	await bother("lag?line=1&ms=50&jitter=100");
	await bother("lag?line=2&ms=25&jitter=50");
	await heard(host, "host at 40");
	await bother("cut?line=1&down=4");
	await heard(host, "host at 78", 90);
	say(ben.text.includes("Ben knocks"), "Ben left and knocked again");
	ben.kill();
	await wait(3);
	ben = copy("Ben", 2, "--again");
	await heard(host, "the keep falls", 120);
	await Promise.all([host, ana, ben].map((p) => p.over));
	for (const p of [host, ana, ben]) for (const l of complaints(p).slice(0, 10)) console.log("     ", l);
	const [h, ...guests] = ["Tim", "Ana", "Ben"].map((who) => JSON.parse(readFileSync(`${dir}/${who}.json`, "utf8")));
	say(!h.wrong.length, `no script errors at the host ${h.wrong}`);
	for (const [i, g] of guests.entries()) {
		const who = ["Ana", "Ben, the second time"][i];
		say(!g.wrong.length, `no script errors for ${who} ${g.wrong}`);
		const times = Object.keys(g.seen);
		// while the game is paused, orders still change things without the clock moving
		const both = times.filter((t) => h.seen[t] && h.seen[t][5] < 0 && g.seen[t][5] < 0);
		const lost = times.filter((t) => !h.seen[t]);
		if (lost.length > 3) console.log(`      not at the host: ${lost.slice(0, 40)}`);
		const off = both.filter((t) => g.seen[t].some((v, i) => (i < 10 ? v !== h.seen[t][i] : Math.abs(v - h.seen[t][i]) > 0.3)));
		say(both.length > 100 && both.length > times.length * 0.95 && !off.length, `${both.length} of ${times.length} moments compared with the host, ${off.length} differ`);
		if (off.length) console.log("     ", off[0], JSON.stringify(g.seen[off[0]]), JSON.stringify(h.seen[off[0]]));
		say(["1 ", "2 "].every((s) => both.some((t) => t.startsWith(s))), "on both stages");
		say(g.said.includes("RUN OVER false"), "saw the end of the run");
		say(g.ended.at(-1) === "The host has left, so the game is over.", `was told: ${g.ended.at(-1)}`);
		const mid = (l) => l.sort((a, b) => a - b)[l.length >> 1];
		console.log(`      order to its effect on screen: middle ${mid(g.trips)} ms, slowest ${g.trips.at(-1)} (${g.trips.length} orders). Waits ${Math.round(mid(g.wait) * 1000)} ms against jitter`);
		say(g.moves.dry < g.moves.steps * 0.02, `units walk evenly: ${(100 * g.moves.dry / g.moves.steps).toFixed(1)}% of steps waited for news, ${(100 * g.moves.slow / g.moves.steps).toFixed(1)}% halting steps and ${(100 * g.moves.jumps / g.moves.steps).toFixed(2)}% jumps (${g.moves.steps} steps)`);
		console.log(`      largest update ${g.sizes[0]} bytes, full ${g.sizes[1]}. Waited: ${[...new Set(g.waited)].join("; ")}. Refused: ${g.refused.length}`);
	}
	console.log(`      host's own walking units: ${(100 * h.moves.slow / h.moves.steps).toFixed(1)}% halting, ${(100 * h.moves.jumps / h.moves.steps).toFixed(2)}% jumps`);
	const rates = h.rates.sort((a, b) => a - b);
	console.log(`      messages a second, everyone together: middle ${rates[rates.length >> 1].toFixed(1)}, most ${rates.at(-1).toFixed(1)}`);
	for (const s of ["Ana is here", "Ben left the game", "Ben is here", "Ana paused the game", "Ben resumed the game", "wants to lift off"]) {
		if (s !== "Ana is here") say(h.said.some((t) => t.includes(s)), `on screen: ${s}`);
	}
	if (shots) for (const f of readdirSync(dir).filter((f) => f.endsWith(".png"))) copyFileSync(`${dir}/${f}`, path.join(shots, f));
}

try {
	const tests = process.argv.slice(2);
	if (online) await play();
	else await local(tests);
} catch (e) {
	say(false, e.stack);
} finally {
	stopAll();
	await wait(0.5);
	rmSync(dir, { recursive: true, force: true, maxRetries: 5, retryDelay: 200 });
}
console.log(bad ? `${bad} FAILED` : "ALL PASSED");
process.exit(bad ? 1 : 0);

async function local(tests) {
	run(process.execPath, [findWrangler(), "dev", "--ip", "127.0.0.1", "--port", "8787", "--inspector-port", "0", "--persist-to", `${dir}/state`,
		"--show-interactive-dev-session=false"], { cwd: path.join(root, "relay"), env: { ...process.env, WRANGLER_SEND_METRICS: "false" } });
	const relay = started[0];
	for (let i = 0; ; i++) {
		const answer = await fetch("http://127.0.0.1:8787/").then((r) => r.text(), () => "");
		if (answer.includes("relay is up")) break;
		if (i > 60 || relay.exitCode !== null) throw new Error("The relay didn't start:\n" + relay.text);
		await wait(0.5);
	}
	run(process.execPath, ["relay/test/cutter.mjs", "8787", "8801"]);
	await wait(0.5);
	const want = (t) => !tests.length || tests.includes(t);
	if (want("play")) await play();
	if (want("cases")) await alone("net_cases");
	if (want("cut")) for (const seed of [7, 8]) await alone("cut_test", `--seed=${seed}`);
	const cry = relay.text.split("\n").filter((l) => /error/i.test(l));
	say(!cry.length, `the relay had no errors ${cry.slice(0, 5).join(" | ")}`);
}
