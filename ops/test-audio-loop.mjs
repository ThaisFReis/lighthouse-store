// web/chain.js makes the long sounds (the sea and music beds) repeat inside the browser (T-101). Godot plays them as
// web samples and only starts them again after they end, which leaves a hole every time round.
// Usage: node test-audio-loop.mjs
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

const src = readFileSync(new URL('../web/chain.js', import.meta.url), 'utf8');
let fails = 0;
const check = (c, m) => { if (!c) { fails++; console.error('FAIL: ' + m); } else console.log('ok: ' + m); };

const started = [];
class AudioBufferSourceNode {
  constructor(seconds) { this.buffer = seconds === null ? null : { duration: seconds }; this.loop = false; }
  start(...args) { started.push(args); }
}
const window = { AudioBufferSourceNode };
const nothing = () => new Promise(() => {});
vm.runInNewContext(src, { window, fetch: nothing, setTimeout() {}, setInterval() {}, localStorage: { getItem: () => null, setItem() {} }, console });

const bed = new AudioBufferSourceNode(28), tune = new AudioBufferSourceNode(32);
const gull = new AudioBufferSourceNode(2.6), click = new AudioBufferSourceNode(0.06), empty = new AudioBufferSourceNode(null);
for (const n of [bed, tune, gull, click, empty]) n.start(0, 1.5);
check(bed.loop && tune.loop, 'the sea and the music repeat in the browser, with no hole');
check(!gull.loop && !click.loop && !empty.loop, 'short sounds play once');
check(started.length === 5 && started[0][1] === 1.5, 'every sound still starts, from where it was asked to');
console.log(fails ? 'audio loop: FAILED' : 'audio loop: all ok');
process.exit(fails ? 1 : 0);
