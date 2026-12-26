// Writes web/thruput.LICENSE.txt with the licence of every package that ends up inside web/thruput.js.
import { existsSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
const meta = JSON.parse(readFileSync("dist/meta.json", "utf8"));
const dirs = new Set();
for (const file of Object.keys(meta.inputs)) {
  const m = file.match(/^(.*node_modules\/(?:@[^/]+\/)?[^/]+)\//);
  if (m) dirs.add(m[1]);
}
const parts = [...dirs].sort().map((dir) => {
  const pkg = JSON.parse(readFileSync(`${dir}/package.json`, "utf8"));
  const file = existsSync(dir) && readdirSync(dir).find((f) => /^(licen[sc]e|notice)/i.test(f));
  return `== ${pkg.name} ${pkg.version} (${pkg.license})\n\n${file ? readFileSync(`${dir}/${file}`, "utf8").trim() : "No licence file in the package."}`;
});
writeFileSync("../../web/thruput.LICENSE.txt", `web/thruput.js is built from thruput/web (npm run build:game) and includes:\n\n${parts.join("\n\n")}\n`);
