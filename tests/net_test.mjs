// Tests online play on this PC: a relay, a bad connection, and up to three headless copies of the game.
//
//   node tests/net_test.mjs [three] [cases] [cut]      all of them if none is named
//
// GODOT is the path to Godot 4.8. WRANGLER is the path to wrangler/bin/wrangler.js, if npm's cache has none.
// It uses ports 8787 and 8800 to 8803, and stops only what it started.
import { spawn, spawnSync } from "node:child_process";
import { existsSync, mkdtempSync, readdirSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const godot = process.env.GODOT ?? "godot";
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
const bother = (how) => fetch(`http://127.0.0.1:8800/${how}`);

function say(ok, what) {
	console.log(`${ok ? "ok  " : "FAIL"} ${what}`);
	if (!ok) bad++;
}

function complaints(p) {
	return p.text.split("\n").filter((l) => /SCRIPT ERROR|ERROR:|Parse Error|FAIL/.test(l));
}

async function alone(scene, ...args) {
	await bother("cut?line=all&down=0"); // the test before may have left a line down
	const p = game(scene, ...args);
	const code = await p.over;
	console.log(p.text.split("\n").filter((l) => /^\[C|^   /.test(l)).join("\n"));
	say(code === 0 && !/SCRIPT ERROR/.test(p.text), `${scene} ended with ${code}`);
	for (const l of complaints(p).slice(0, 10)) console.log("     ", l);
}

async function three() {
	await bother("cut?line=all&down=0");
	const copies = ["Tim", "Ana", "Ben"].map((who, i) =>
		game("net_test", `--relay=ws://127.0.0.1:${8801 + i}`, `--name=${who}`, `--out=${who}`, `--dir=${dir}`, `--role=${i ? "guest" : "host"}`),
	);
	while (!existsSync(`${dir}/code.txt`)) await wait(0.1);
	await wait(2);
	// The 150 KB stages leave at 1, 19 and 45 seconds, so some cuts fall right into one
	const plan = [
		[8, "cut?line=1&down=5"], [18.9, "cut?line=0&down=4"], [31, "stall?line=2&down=2"],
		[44.95, "cut?line=2&down=1"], [45.4, "cut?line=1&down=0.5"], [55, "cut?line=all&down=3"], [62, "cut?line=0&down=0"],
	];
	const from = Date.now();
	for (const [at, how] of plan) {
		await wait(at - (Date.now() - from) / 1000);
		await bother(how);
	}
	await Promise.all(copies.map((p) => p.over));
	for (const p of copies) for (const l of complaints(p).slice(0, 10)) say(false, l);
	const [host, ...guests] = ["Tim", "Ana", "Ben"].map((who) => JSON.parse(readFileSync(`${dir}/${who}.json`, "utf8")));
	const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
	say(host.wrong.length === 0, `host noticed nothing wrong ${host.wrong}`);
	say(same(guests[0].events, guests[1].events), `both guests got the same ${guests[0].events.length} events and stages in the same order`);
	for (const g of guests) {
		const hits = g.events.filter((e) => e.startsWith("hit"));
		say(g.wrong.length === 0, `${g.name} noticed nothing wrong ${g.wrong}`);
		say(same(hits, host.sent), `${g.name} got all ${host.sent.length} of the host's events, once and in order (${hits.length})`);
		say(same(g.stages, host.stages) && g.stages.length === 3, `${g.name} got ${g.stages.length} stages of 150 KB`);
		say(same(host.commands[g.name], g.sent), `the host got all ${g.sent.length} of ${g.name}'s commands, once and in order`);
		say(g.snapshots > host.snapped * 0.5, `${g.name} got ${g.snapshots} of ${host.snapped} snapshots, the rest fell into cuts`);
		say(same(g.players, host.players) && g.still && host.still, `${g.name} stood still while waiting, and ends with the same players`);
		console.log(`     command to answer: middle ${g.trips[g.trips.length >> 1]} ms. Saw: ${[...new Set(g.waited.map((w) => w.replace(/, .*/, "")))].join("; ")}`);
	}
	const secs = 85;
	const all = host.relay.sent + host.relay.heard;
	console.log(`     messages: ${all} at the host in about ${secs} s, ${(all / secs).toFixed(1)} a second; ten-second averages up to ${Math.max(...host.rates).toFixed(1)}`);
	console.log(`     sent by each: ${[host, ...guests].map((c) => c.relay.sent).join(", ")}   still kept: ${[host, ...guests].map((c) => c.kept).join(", ")}`);
}

try {
	const tests = process.argv.slice(2);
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
	if (want("three")) await three();
	if (want("cases")) await alone("net_cases");
	if (want("cut")) for (const seed of [7, 8]) await alone("cut_test", `--seed=${seed}`);
	const cry = relay.text.split("\n").filter((l) => /error/i.test(l));
	say(!cry.length, `the relay had no errors ${cry.slice(0, 5).join(" | ")}`);
} catch (e) {
	say(false, e.stack);
} finally {
	stopAll();
	await wait(0.5);
	rmSync(dir, { recursive: true, force: true, maxRetries: 5, retryDelay: 200 });
}
console.log(bad ? `${bad} FAILED` : "ALL PASSED");
process.exit(bad ? 1 : 0);
