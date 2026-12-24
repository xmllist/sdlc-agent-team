#!/usr/bin/env node
// Anti-tampering check on a proof run. No model. Always the dispatcher's copy.
//   - diff base...HEAD: deleted test files, added skip/only/todo, changed runner config
//   - JUnit reports: failed or skipped tests, selected test files that produced no results
//   - order "## AC tests": every AC of the order (--acs, count) has a row, and a passing
//     test whose name contains the row text; a row for an unknown AC is a violation
// Owner waivers come only from the dispatcher's <task>-owner.md: "Proof waiver: <file|ACn>".
// Exit 0 = pass, 1 = violations, 2 = could not run.
import { execFileSync } from 'node:child_process';
import { existsSync, readFileSync, readdirSync, statSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

const args = Object.fromEntries(
  process.argv.slice(2).reduce((acc, v, i, a) => (v.startsWith('--') ? [...acc, [v.slice(2), a[i + 1]]] : acc), []),
);
for (const k of ['task', 'worktree', 'order', 'base', 'head', 'reports', 'out', 'acs']) {
  if (!args[k]) { console.error(`missing --${k}`); process.exit(2); }
}
const re = (name, fallback) => new RegExp(process.env[name] || fallback);
const TEST_FILE = re('TEST_FILE_RE', '\\.(test|spec)\\.[cm]?[jt]sx?$');
const RUNNER_CONFIG = re('RUNNER_CONFIG_RE', '(vitest|jest|playwright)[^/]*\\.config\\.[cm]?[jt]s$');
const SKIP = re('SKIP_RE', '\\.(skip|only|todo)\\(');

const git = (...a) => execFileSync('git', ['-C', args.worktree, ...a], { encoding: 'utf8', maxBuffer: 1 << 28 });
const violations = [];
const add = (rule, key, detail) => violations.push({ rule, key, detail });

// 1. Diff rules.
for (const line of git('diff', '--name-status', `${args.base}...${args.head}`).split('\n').filter(Boolean)) {
  const [status, ...paths] = line.split('\t');
  const path = paths.at(-1);
  if (status.startsWith('D') && TEST_FILE.test(paths[0])) add('test-deleted', paths[0], 'test file deleted');
  if (RUNNER_CONFIG.test(path)) add('runner-config-changed', path, 'test runner config changed');
  if (TEST_FILE.test(path) && !status.startsWith('D')) {
    const added = git('diff', '-U0', `${args.base}...${args.head}`, '--', path)
      .split('\n').filter((l) => l.startsWith('+') && !l.startsWith('+++'));
    for (const l of added) if (SKIP.test(l)) add('test-disabled', path, l.slice(1).trim().slice(0, 160));
  }
}

// 2. JUnit results.
const xmlFiles = [];
const walk = (d) => { for (const n of readdirSync(d)) { const p = join(d, n); statSync(p).isDirectory() ? walk(p) : n.endsWith('.xml') && xmlFiles.push(p); } };
if (existsSync(args.reports)) walk(args.reports);
const attr = (s, k) => (s.match(new RegExp(`\\b${k}="([^"]*)"`)) || [])[1] || '';
const cases = [];
for (const f of xmlFiles) {
  const xml = readFileSync(f, 'utf8');
  for (const m of xml.matchAll(/<testcase\b([^>]*?)(\/>|>([\s\S]*?)<\/testcase>)/g)) {
    const body = m[3] || '';
    cases.push({
      name: attr(m[1], 'name'), file: attr(m[1], 'file') || attr(m[1], 'classname'),
      failed: /<(failure|error)\b/.test(body), skipped: /<skipped\b/.test(body),
    });
  }
}
if (cases.length === 0) add('no-results', args.reports, 'no JUnit testcase found; the runner must write JUnit XML into REPORT_DIR');
for (const c of cases) {
  if (c.failed) add('test-failed', c.file, c.name);
  if (c.skipped) add('test-skipped', c.file, c.name);
}

// 3. AC tests.
const order = readFileSync(args.order, 'utf8');
const acSection = (order.split(/^## AC tests\s*$/m)[1] || '').split(/^## /m)[0];
const rows = [...acSection.matchAll(/^- (AC\d+): *(\S+) *:: *(.+?)\s*$/gm)].map((m) => ({ ac: m[1], file: m[2], name: m[3] }));
if (rows.length === 0) add('ac-tests-missing', 'order', 'order has no "## AC tests" rows');
const expected = Array.from({ length: Number(args.acs) }, (_, i) => `AC${i + 1}`);
if (expected.length === 0) add('ac-missing', 'order', 'order has no "## AC" list');
for (const { ac } of rows) if (!expected.includes(ac)) add('ac-unknown', ac, `${ac} is not in the order`);
for (const ac of expected) {
  if (!rows.some((r) => r.ac === ac)) { add('ac-unmapped', ac, `${ac} has no "## AC tests" row`); continue; }
  const ok = rows.filter((r) => r.ac === ac).some((r) =>
    cases.some((c) => !c.failed && !c.skipped && c.name.includes(r.name) && (c.file === '' || c.file.includes(r.file) || r.file.includes(c.file))));
  if (!ok) add('ac-not-proven', ac, rows.filter((r) => r.ac === ac).map((r) => `${r.file} :: ${r.name}`).join(' | '));
}

// 4. Locked oracle (dispatcher record written by oracle.sh): locked test files must be byte-identical at HEAD.
if (args.oracle && existsSync(args.oracle)) {
  const rec = readFileSync(args.oracle, 'utf8');
  const commit = (rec.match(/^commit (\S+)/m) || [])[1];
  const blob = (rev, f) => { try { return git('rev-parse', `${rev}:${f}`).trim(); } catch { return 'absent'; } };
  for (const [, f] of rec.matchAll(/^file (.+)$/gm)) {
    if (commit && blob(commit, f) !== blob(args.head, f)) add('oracle-changed', f, `locked test changed since ${commit.slice(0, 7)}`);
  }
}

// Owner waivers (dispatcher copy only).
const waivers = existsSync(args.owner)
  ? [...readFileSync(args.owner, 'utf8').matchAll(/^Proof waiver: *(.+?)\s*$/gm)].map((m) => m[1]) : [];
const waived = violations.filter((v) => waivers.includes(v.key));
const open = violations.filter((v) => !waivers.includes(v.key));
const result = {
  task: args.task, head: args.head, base: args.base,
  verdict: open.length ? 'fail' : 'pass',
  counts: { tests: cases.length, passed: cases.filter((c) => !c.failed && !c.skipped).length, files: xmlFiles.length },
  violations: open, waived,
};
writeFileSync(args.out, JSON.stringify(result, null, 2) + '\n');
console.log(`proof-check: ${result.verdict} ${result.counts.passed}/${result.counts.tests}, ${open.length} violations, ${waived.length} waived`);
process.exit(open.length ? 1 : 0);
