// A small decoder for raw LZMA data of known size. Call step(n) until it returns
// true; each call unpacks about n more bytes, so the page can redraw in between.
function lzmaDecoder(src, size, lc, lp, pb) {
	'use strict';
	const out = new Uint8Array(size);
	const posMask = (1 << pb) - 1, lpMask = (1 << lp) - 1;
	// All probabilities live in one array, at these offsets.
	const IS_MATCH = 0, IS_REP = 192, REP0 = 204, REP1 = 216, REP2 = 228, REP0_LONG = 240, SLOT = 432,
		DIST = 688, ALIGN = 816, LEN = 832, REP_LEN = 1346, LITERAL = 1860;
	const probs = new Uint16Array(LITERAL + (0x300 << (lc + lp))).fill(1024);
	let range = 0xFFFFFFFF, code = 0, ip = 5, op = 0;
	let state = 0, rep0 = 1, rep1 = 1, rep2 = 1, rep3 = 1;
	for (let i = 1; i < 5; i++) code = ((code << 8) | src[i]) >>> 0;

	function bit(i) {
		const p = probs[i], bound = (range >>> 11) * p;
		let b;
		if (code < bound) {
			range = bound;
			probs[i] = p + ((2048 - p) >>> 5);
			b = 0;
		} else {
			range -= bound;
			code -= bound;
			probs[i] = p - (p >>> 5);
			b = 1;
		}
		if (range < 0x1000000) {
			range = (range << 8) >>> 0;
			code = ((code << 8) | src[ip++]) >>> 0;
		}
		return b;
	}
	function tree(base, bits) {
		let m = 1;
		for (let i = 0; i < bits; i++) m = (m << 1) | bit(base + m);
		return m - (1 << bits);
	}
	function reverseTree(base, bits) {
		let m = 1, v = 0;
		for (let i = 0; i < bits; i++) {
			const b = bit(base + m);
			m = (m << 1) | b;
			v |= b << i;
		}
		return v;
	}
	function direct(bits) {
		let v = 0;
		while (bits--) {
			range >>>= 1;
			let b = 0;
			if (code >= range) {
				code -= range;
				b = 1;
			}
			v = (v << 1) | b;
			if (range < 0x1000000) {
				range = (range << 8) >>> 0;
				code = ((code << 8) | src[ip++]) >>> 0;
			}
		}
		return v;
	}
	function length(base, ps) {
		if (!bit(base)) return tree(base + 2 + (ps << 3), 3);
		if (!bit(base + 1)) return 8 + tree(base + 130 + (ps << 3), 3);
		return 16 + tree(base + 258, 8);
	}
	function step(n) {
		const stop = Math.min(size, op + n);
		while (op < stop) {
			const ps = op & posMask;
			if (!bit(IS_MATCH + (state << 4) + ps)) {
				const prev = op ? out[op - 1] : 0;
				const base = LITERAL + 0x300 * (((op & lpMask) << lc) + (prev >>> (8 - lc)));
				let sym = 1;
				if (state >= 7) {
					let m = out[op - rep0];
					do {
						const mb = (m >>> 7) & 1;
						m <<= 1;
						const b = bit(base + ((1 + mb) << 8) + sym);
						sym = (sym << 1) | b;
						if (mb !== b) break;
					} while (sym < 256);
				}
				while (sym < 256) sym = (sym << 1) | bit(base + sym);
				out[op++] = sym;
				state = state < 4 ? 0 : state < 10 ? state - 3 : state - 6;
				continue;
			}
			let len;
			if (bit(IS_REP + state)) {
				if (!bit(REP0 + state)) {
					if (!bit(REP0_LONG + (state << 4) + ps)) {
						out[op] = out[op - rep0];
						op++;
						state = state < 7 ? 9 : 11;
						continue;
					}
				} else {
					let d;
					if (!bit(REP1 + state)) {
						d = rep1;
					} else {
						if (!bit(REP2 + state)) {
							d = rep2;
						} else {
							d = rep3;
							rep3 = rep2;
						}
						rep2 = rep1;
					}
					rep1 = rep0;
					rep0 = d;
				}
				len = length(REP_LEN, ps);
				state = state < 7 ? 8 : 11;
			} else {
				rep3 = rep2;
				rep2 = rep1;
				rep1 = rep0;
				len = length(LEN, ps);
				state = state < 7 ? 7 : 10;
				const slot = tree(SLOT + (Math.min(len, 3) << 6), 6);
				rep0 = slot;
				if (slot >= 4) {
					const bits = (slot >>> 1) - 1;
					rep0 = (2 | (slot & 1)) << bits;
					if (slot < 14) rep0 += reverseTree(DIST + rep0 - slot, bits);
					else rep0 += (direct(bits - 4) << 4) + reverseTree(ALIGN, 4);
				}
				rep0++;
			}
			len += 2;
			if (rep0 > op || rep0 < 1 || op + len > size) throw new Error('The game data in this page is damaged.');
			for (const end = op + len; op < end; op++) out[op] = out[op - rep0];
		}
		return op >= size;
	}
	return { out, step, done: () => op };
}
