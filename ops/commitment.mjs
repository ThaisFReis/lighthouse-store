import { createHash } from 'node:crypto';

// day (4 bytes BE) | omen (4 bytes BE) | salt (32 bytes), hashed with SHA-256: the contract's preimage.
export function commitment(day, omen, salt) {
  const head = Buffer.alloc(8);
  head.writeUInt32BE(day, 0);
  head.writeUInt32BE(omen, 4);
  return createHash('sha256').update(Buffer.concat([head, salt])).digest();
}
