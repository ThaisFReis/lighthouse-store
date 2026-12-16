// INV-04: the commitment preimage is identical in Rust, JavaScript and GDScript.
// Golden vector: day=1, omen=2, salt=0x07 x 32.
import assert from 'node:assert/strict';
import { commitment } from './commitment.mjs';

const GOLDEN = 'eb73adf21459d2d2959ac61e1c76343653bc06487765c0cfa2e29ff08ddbaea0';
const got = commitment(1, 2, Buffer.alloc(32, 7)).toString('hex');
assert.equal(got, GOLDEN);
assert.notEqual(commitment(1, 3, Buffer.alloc(32, 7)).toString('hex'), GOLDEN);
assert.notEqual(commitment(2, 2, Buffer.alloc(32, 7)).toString('hex'), GOLDEN);
console.log('commitment golden vector: ok');
