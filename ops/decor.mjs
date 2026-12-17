// Day-rate helpers for the keeper (T-037): which world days still need `roll_rate`, and how to log a rate.

// Days of the current season that have started and have no rate yet, oldest first.
export function daysToRoll({ start, dayLen, window = 30 }, nowSec, rolled) {
  if (nowSec < start || dayLen <= 0) return [];
  const today = Math.min(window, Math.floor((nowSec - start) / dayLen) + 1);
  const due = [];
  for (let d = 1; d <= today; d++) if (!rolled.has(d)) due.push(d);
  return due;
}

// Contract errors that only mean "not yet": NoOracle (17), NoRate (18), DayNotStarted (6).
export function isSoftRollError(message) {
  return /Error\(Contract, #(6|17|18)\)/.test(String(message));
}

// Rates carry 14 decimals (the oracle's), as USD per XLM.
export function rateLine(day, rate, reference) {
  const usd = Number(rate) / 1e14;
  const k = Number(rate) / Number(reference);
  return `day ${day} rate ${usd.toFixed(4)} USD/XLM (${k.toFixed(4)}x the reference)`;
}
