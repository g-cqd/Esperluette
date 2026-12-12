import { spawnSync } from "node:child_process";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const HERE = dirname(fileURLToPath(import.meta.url));
const SUITES = {
  "01": "01-task-board-ssr/run.mjs",
  "02": "02-shadcn-tasks/run.mjs",
  "03": "03-async-streaming/run.mjs",
  "04": "04-virtual-list-100k/run.mjs",
  "05": "05-offline-sync-soak/run.mjs",
  "06": "06-speed-demons/run.mjs",
  "07": "07-diverse-workloads/run.mjs",
};

const requested = process.argv.slice(2);
const keys = requested.length ? requested : Object.keys(SUITES);

for (const key of keys) {
  const rel = SUITES[key];
  if (!rel) {
    console.error(`Unknown suite "${key}". Available: ${Object.keys(SUITES).join(", ")}`);
    process.exit(1);
  }
  console.log(`\n==================== Suite ${key}: ${rel} ====================`);
  const r = spawnSync("bun", [join(HERE, rel)], { stdio: "inherit" });
  if (r.status !== 0) {
    console.error(`Suite ${key} exited with status ${r.status}`);
    process.exit(r.status || 1);
  }
}
