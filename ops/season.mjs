// Season plan for the keeper (T-040, DEC-033, DEC-034): what is due now and how long to sleep. No network.

export const DAYS = 7; // nights of the story
export const WINDOW_DAYS = 30; // rate days of a season's window (contract constant)
const MAX_SLEEP = 3600;
const SLACK = 2; // the ledger clock trails the wall clock a little

// conf: { start, dayLen } in seconds; state: { revealed: Set<day>, rolled: Set<rate day> }.
export function planKeeper(conf, nowSec, state) {
  const start = Number(conf.start);
  const dayLen = Number(conf.dayLen ?? conf.day_len);
  const days = Number(conf.days ?? DAYS);
  const end = start + dayLen * WINDOW_DAYS;
  if (nowSec < start) return { reveal: [], roll: [], newSeason: false, sleep: Math.min(MAX_SLEEP, start - nowSec + SLACK) };
  const today = Math.min(WINDOW_DAYS, Math.floor((nowSec - start) / dayLen) + 1);
  const reveal = [];
  for (let d = 1; d <= days; d++) if (!state.revealed.has(d)) reveal.push(d);
  const roll = [];
  for (let d = 1; d <= today; d++) if (!state.rolled.has(d)) roll.push(d);
  const newSeason = nowSec >= end;
  const nextAt = today < WINDOW_DAYS ? start + today * dayLen : end;
  const sleep = newSeason ? 0 : Math.min(MAX_SLEEP, Math.max(1, nextAt - nowSec + SLACK));
  return { reveal, roll, newSeason, sleep };
}

export function nextSeasonStart(nowSec, gap) {
  return nowSec + gap;
}

// Runs the keeper's cycle until it says 'stop'. A failed read or write (a busy or unreachable RPC) is logged and
// tried again later: the keeper must not die with it (T-093).
export async function keepGoing(cycle, { sleep, log, retryMs = 30000, once = false }) {
  for (;;) {
    try {
      if ((await cycle()) === 'stop') return;
    } catch (e) {
      if (once) throw e;
      log(`keeper: ${e.message}; trying again in ${retryMs / 1000}s`);
      await sleep(retryMs);
    }
  }
}
