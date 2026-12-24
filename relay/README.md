# Join-code relay

Lets friends join a game with a five-letter code, with no router setup. The host and the guests all connect outward to it, and it passes messages along. It never reads them, and it stores nothing but the codes and keys of open games.

## Put it online

It runs on a free Cloudflare account. No card and no domain are needed.

1. Make an account at <https://dash.cloudflare.com/sign-up>.
2. Install Node 22.19 or later from <https://nodejs.org>.
3. Open a terminal in this `relay` folder and run `npx wrangler login`. A browser page asks you to allow it.
4. Run `npx wrangler deploy`. The first time, it asks you to pick a `workers.dev` name for the account.
5. It prints an address such as `https://rtsrougue-relay.YOUR-NAME.workers.dev`. Open it in a browser. It should say "RTSRougue relay is up."
6. Put that address into `ADDRESS` in `scripts/net/relay_link.gd`, starting with `wss://` instead of `https://`. "Play with friends" then appears in the menu.

This is done: since 24 December 2026 it runs at `rtsrougue-relay.gitgudgolf.workers.dev`, beside the relays of other games on the same account. Their daily allowance is shared. To test the game through it: `RELAY=wss://rtsrougue-relay.gitgudgolf.workers.dev node tests/net_test.mjs`.
7. Build the game again with `tools/build.sh` and give everyone the new download.

The address is not a secret. Anyone who found it could open rooms and use up the daily allowance.

## What the free plan allows

100,000 requests a day for the whole account, starting again at midnight UTC. Twenty messages sent to the relay count as one request, and what it sends out is free. So hours of play a day = 555 / (messages per second from everyone together). Past the limit, games being played break off too.

## Changing it later

- `npx wrangler deploy` again. This cuts everyone who is playing at that moment. The game gets back in by itself.
- Wait two minutes before judging a new version: new codes can fail for a moment.
- If messages change in a way older downloads can't read, add `/v2/` beside `/v1/`, and raise `PROTOCOL` in `scripts/net/net.gd`.
- More than three players: raise `MAX_GUESTS` in `src/relay.js` and `MAX_PLAYERS` in `scripts/net/net.gd`.

## Try it on your own PC

`npx wrangler dev --port 8787` in this folder, then start the game with `-- --relay=ws://127.0.0.1:8787`. This needs no account.

`node tests/net_test.mjs` in the project folder starts a relay, a bad connection (`test/cutter.mjs`) and three copies of the game, and compares what each one received.
