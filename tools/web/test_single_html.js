// Plays the one-file build in Chromium, inside a sandboxed frame that allows no network.
//   node tools/web/test_single_html.js build/RTSRougue.html /tmp/shots
// Needs Playwright with Chromium (npm install playwright, outside this folder).
const fs = require('fs');
const http = require('http');
const path = require('path');
const { chromium } = require('playwright');

const [file, shots] = process.argv.slice(2);
const CSP = "default-src 'none'; script-src 'unsafe-inline' 'wasm-unsafe-eval' 'unsafe-eval' blob: data:; style-src 'unsafe-inline'; "
	+ "img-src data: blob:; connect-src 'none'; worker-src blob:; media-src blob: data:";
const W = 1280, H = 720;

(async () => {
	fs.mkdirSync(shots, { recursive: true });
	const game = fs.readFileSync(file);
	const server = http.createServer((req, res) => {
		res.setHeader('content-type', 'text/html');
		if (req.url === '/game') {
			res.setHeader('content-security-policy', CSP);
			res.end(game);
		} else {
			res.end(`<body style="margin:0;height:3000px"><iframe sandbox="allow-scripts" src="/game" style="border:0;width:${W}px;height:${H}px"></iframe>`);
		}
	}).listen(0);
	const browser = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
	const page = await browser.newPage({ viewport: { width: W, height: H } });
	const log = [], requests = [];
	page.on('console', (m) => log.push(`[${m.type()}] ${m.text()}`));
	page.on('pageerror', (e) => log.push(`[pageerror] ${e.message}`));
	page.on('request', (r) => requests.push(r.url().slice(0, 100)));
	const shot = (name) => page.screenshot({ path: path.join(shots, name + '.png'), timeout: 120000 });
	// Reads screenshots back inside a blank page: finds the orange Play button, and measures how much two pictures differ.
	const reader = await browser.newPage();
	const pixels = (name, other) => reader.evaluate(async ([a, b]) => {
		const load = async (data) => {
			const img = await createImageBitmap(new Blob([Uint8Array.from(atob(data), (c) => c.charCodeAt(0))]));
			const ctx = new OffscreenCanvas(img.width, img.height).getContext('2d');
			ctx.drawImage(img, 0, 0);
			return ctx.getImageData(0, 0, img.width, img.height);
		};
		const { data, width, height } = await load(a);
		let best = { run: 0 };
		for (let y = 0; y < height; y++) {
			for (let x = 0, run = 0; x < width; x++) {
				const i = (y * width + x) * 4;
				run = data[i] > 235 && Math.abs(data[i + 1] - 138) < 25 && data[i + 2] < 80 ? run + 1 : 0;
				if (run > best.run) best = { run, x: x - run / 2, y: y + 10 };
			}
		}
		let changed = 0;
		if (b) {
			const old = (await load(b)).data;
			for (let i = 0; i < data.length; i += 4) if (Math.abs(data[i] - old[i]) + Math.abs(data[i + 1] - old[i + 1]) + Math.abs(data[i + 2] - old[i + 2]) > 40) changed++;
		}
		return { button: best, changed: changed / (width * height) };
	}, [name, other].filter(Boolean).map((n) => fs.readFileSync(path.join(shots, n + '.png')).toString('base64')));
	const failures = [];
	const check = (ok, what) => { console.log((ok ? 'ok    ' : 'FAIL  ') + what); if (!ok) failures.push(what); };

	const start = Date.now();
	await page.goto(`http://localhost:${server.address().port}/`);
	const frame = page.frames()[1];
	await shot('1_loading');
	await frame.waitForFunction(() => document.getElementById('load').hidden || document.getElementById('bar').hidden, null, { timeout: 240000 });
	check(await frame.evaluate(() => document.getElementById('load').hidden), 'the game starts');
	console.log(`      started after ${((Date.now() - start) / 1000).toFixed(1)} s`);
	await page.waitForTimeout(8000);
	await shot('2_menu');
	const { button } = await pixels('2_menu');
	check(button.run > 80, `the Play button is on the menu (at ${button.x}, ${button.y})`);
	await page.mouse.move(button.x, button.y);
	await page.waitForTimeout(1000);
	await page.mouse.click(button.x, button.y, { delay: 600 });
	check(await frame.evaluate(() => document.hasFocus() && document.activeElement.id === 'canvas'), 'a click gives the game the keyboard');
	await page.waitForTimeout(20000);
	await shot('3_stage');
	check((await pixels('3_stage', '2_menu')).changed > 0.5, 'Play leaves the menu and loads a stage');
	await page.mouse.move(W / 2, H / 2);
	await page.evaluate(() => window.scrollTo(0, 0));
	const prevented = await frame.evaluate(() => {
		window.seen = {};
		for (const t of ['keydown', 'wheel', 'contextmenu']) window.addEventListener(t, (e) => { window.seen[e.code || t] = e.defaultPrevented; });
	}).then(async () => {
		for (const k of ['Tab', 'F1', 'F2', 'Space', 'ArrowRight']) { await page.keyboard.press(k); await page.waitForTimeout(300); }
		await page.mouse.click(W / 2, H / 2, { button: 'right' });
		await page.mouse.wheel(0, 200);
		await page.waitForTimeout(500);
		return frame.evaluate(() => window.seen);
	});
	for (const k of ['Tab', 'F1', 'F2', 'Space', 'ArrowRight', 'wheel', 'contextmenu']) check(prevented[k] === true, `the browser ignores ${k}`);
	check(await page.evaluate(() => scrollY) === 0, 'the outer page does not scroll');
	check(await frame.evaluate(() => document.activeElement.id === 'canvas'), 'Tab does not leave the game');
	await page.keyboard.press('Tab');
	await page.waitForTimeout(3000);
	await shot('4_idle_worker');
	await page.keyboard.down('ArrowRight');
	await page.waitForTimeout(4000);
	await page.keyboard.up('ArrowRight');
	await shot('5_camera_moved');
	check((await pixels('5_camera_moved', '4_idle_worker')).changed > 0.2, 'the arrow key moves the camera');
	await page.keyboard.press('Space');   // back to the base, which lands in the middle of the view
	await page.waitForTimeout(2000);
	await page.mouse.click(W / 2, H / 2, { delay: 600 });
	await page.waitForTimeout(3000);
	await shot('6_base_selected');
	const fps = await frame.evaluate(() => new Promise((done) => {
		let n = 0; const t = performance.now();
		(function tick() { n++; if (performance.now() - t > 4000) done(n / 4); else requestAnimationFrame(tick); }());
	}));
	console.log(`      ${fps.toFixed(1)} frames per second (software rendering)`);
	console.log('Requests:\n  ' + requests.join('\n  '));
	console.log(`Console (${log.length} lines):\n  ` + [...new Set(log)].slice(0, 40).join('\n  '));
	await browser.close();
	server.close();
	console.log(failures.length ? `${failures.length} FAILED` : 'All passed. Look at the screenshots too.');
	process.exit(failures.length ? 1 : 0);
})().catch((e) => { console.error(e); process.exit(1); });
