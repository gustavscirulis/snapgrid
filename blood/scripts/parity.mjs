#!/usr/bin/env node
// Read-only parity compare for SnapGrid search results (Blood vs Node snap).
// Usage: node scripts/parity.mjs <blood.json> <node.json> [--limit N]
// Compares the first N (default 10) result ids and reports the exact diff.
// Order-only differences are accepted when the ids match and every shared
// item has an equal score (i.e. a score tie reordered them).
import fs from "node:fs";

function usageErr(msg) {
  if (msg) console.error(`parity: ${msg}`);
  console.error("usage: node scripts/parity.mjs <blood.json> <node.json> [--limit N]");
  process.exit(2);
}

const args = process.argv.slice(2);
let limit = 10;
const files = [];
for (let i = 0; i < args.length; i++) {
  const a = args[i];
  if (a === "--limit") {
    const v = Number(args[++i]);
    if (!Number.isInteger(v) || v <= 0) usageErr(`bad --limit: ${args[i]}`);
    limit = v;
  } else if (a.startsWith("--limit=")) {
    const v = Number(a.slice("--limit=".length));
    if (!Number.isInteger(v) || v <= 0) usageErr(`bad --limit: ${a}`);
    limit = v;
  } else if (a.startsWith("--")) {
    usageErr(`unknown option: ${a}`);
  } else {
    files.push(a);
  }
}
if (files.length !== 2) usageErr("need exactly two JSON files");

function load(file, label) {
  let text;
  try {
    text = fs.readFileSync(file, "utf8");
  } catch (e) {
    console.error(`FAIL parity: cannot read ${label} file ${file}: ${e.message}`);
    process.exit(2);
  }
  let doc;
  try {
    doc = JSON.parse(text);
  } catch (e) {
    console.error(`FAIL parity: ${label} output is not valid JSON (${file}): ${e.message}`);
    process.exit(2);
  }
  if (!doc || typeof doc !== "object" || !Array.isArray(doc.results)) {
    console.error(`FAIL parity: ${label} JSON has no results array (${file})`);
    process.exit(2);
  }
  return doc;
}

const blood = load(files[0], "blood");
const node = load(files[1], "node");

const bTop = blood.results.slice(0, limit);
const nTop = node.results.slice(0, limit);
const bIds = bTop.map((r) => String(r.id ?? ""));
const nIds = nTop.map((r) => String(r.id ?? ""));

console.log(`info blood count=${blood.count ?? bTop.length} results=${blood.results.length}`);
console.log(`info node  count=${node.count ?? nTop.length} results=${node.results.length}`);
console.log(`info blood ids: ${bIds.join(",")}`);
console.log(`info node  ids: ${nIds.join(",")}`);

let identical = bIds.length === nIds.length;
if (identical) {
  for (let i = 0; i < bIds.length; i++) {
    if (bIds[i] !== nIds[i]) {
      identical = false;
      break;
    }
  }
}

if (identical) {
  console.log(`PASS parity: first ${limit} result ids identical in order`);
  process.exit(0);
}

const bSet = new Set(bIds);
const nSet = new Set(nIds);
const missingInBlood = nIds.filter((id) => !bSet.has(id));
const extraInBlood = bIds.filter((id) => !nSet.has(id));
const sameSet = missingInBlood.length === 0 && extraInBlood.length === 0;

const maxLen = Math.max(bIds.length, nIds.length);
for (let i = 0; i < maxLen; i++) {
  if (bIds[i] !== nIds[i]) {
    console.log(`DIFF pos ${i}: blood=${bIds[i] ?? "<none>"} node=${nIds[i] ?? "<none>"}`);
  }
}
if (missingInBlood.length) console.log(`DIFF missing in blood: ${missingInBlood.join(",")}`);
if (extraInBlood.length) console.log(`DIFF extra in blood: ${extraInBlood.join(",")}`);

if (!sameSet) {
  console.log(`FAIL parity: top-${limit} id sets differ (missing=${missingInBlood.length} extra=${extraInBlood.length})`);
  process.exit(1);
}

const bMap = new Map(bTop.map((r) => [String(r.id ?? ""), r]));
const nMap = new Map(nTop.map((r) => [String(r.id ?? ""), r]));
const EPS = 1e-6;
const scoreDiffs = [];
for (const id of bIds) {
  const bs = bMap.get(id)?.score;
  const ns = nMap.get(id)?.score;
  const bothNum = typeof bs === "number" && typeof ns === "number";
  if (!bothNum || Math.abs(bs - ns) > EPS) {
    scoreDiffs.push(`${id}: blood=${bs} node=${ns}`);
  }
}
if (scoreDiffs.length) {
  console.log(`DIFF score mismatch: ${scoreDiffs.join(" | ")}`);
  console.log(`FAIL parity: same top-${limit} ids but scores differ`);
  process.exit(1);
}
console.log(`PASS parity (tie order): same top-${limit} ids and equal scores; only tied order differs`);
process.exit(0);
