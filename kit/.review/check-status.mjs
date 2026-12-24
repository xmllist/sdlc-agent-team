// This exception to model review is only for one existing row on the committed status board.
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { join, resolve } from 'node:path';
import { run } from 'node:test';

const [, , task, candidate, base, head, repo, target, suite, orders] = process.argv;
const trusted = fileURLToPath(new URL('../', import.meta.url));
const board = 'docs/STATUS.md';
const git = (cwd, ...args) => execFileSync('git', ['-C', cwd, ...args], { encoding: 'utf8' });

function requireCheck(valid, message) {
  if (!valid) throw new Error(message);
}

function checkIdentity() {
  for (const [cwd, revision] of [[trusted, base], [candidate, head]]) {
    requireCheck(git(cwd, 'rev-parse', 'HEAD').trim() === revision &&
      !git(cwd, 'status', '--porcelain', '--untracked-files=all'), 'checkout changed during STATUS verification');
  }
}

function mergedRefs() {
  const before = git(candidate, 'show', base + ':' + board).split('\n');
  const after = git(candidate, 'show', head + ':' + board).split('\n');
  const start = before.indexOf('<!-- status-board:start -->');
  const end = before.indexOf('<!-- status-board:end -->');
  const matches = (line) => line.startsWith('| ' + task + ' ');
  const index = before.findIndex(matches);
  requireCheck(start >= 0 && start < index && index < end && before.filter(matches).length === 1 &&
    before.length === after.length && before.every((line, i) => i === index || line === after[i]),
    'expected only the existing task row to change');

  const parse = (line) => /^\| ([^|]+?) +\| ([^|]+?) +\| *([^|]*?) *\| (—|#[1-9]\d*) +\|$/.exec(line);
  const old = parse(before[index]);
  const next = parse(after[index]);
  requireCheck(old && next && ['registered', 'in-review', 'review-passed'].includes(old[2]) &&
    next[2] === 'merged' && next[3] === old[3] && next[4] !== '—', 'invalid transition to merged');
  const carry = old[4] !== '—' && old[4] !== next[4];
  requireCheck(next[1] === old[1] + (carry ? ' (' + old[4] + ')' : ''), 'unexpected title or lost PR');
  return carry ? [old[4], next[4]] : [next[4]];
}

function verifyPr(ref) {
  const number = ref.slice(1);
  const pr = JSON.parse(execFileSync('gh', [
    'pr', 'view', number, '--repo', 'github.com/' + repo,
    '--json', 'number,state,baseRefName,title,mergeCommit',
  ], { cwd: trusted, encoding: 'utf8', timeout: 9000, killSignal: 'SIGKILL', stdio: ['ignore', 'pipe', 'pipe'] }));
  const oid = pr?.mergeCommit?.oid;
  const scope = /^[a-z]+\(([^)]+)\)!?: \S/.exec(pr?.title)?.[1];
  requireCheck(Number.isSafeInteger(pr?.number) && String(pr.number) === number && scope === task &&
    pr.state === 'MERGED' && pr.baseRefName === target && typeof oid === 'string' && /^[a-f0-9]{40}$/.test(oid),
    'missing or mismatched merge evidence for ' + ref);
  git(trusted, 'merge-base', '--is-ancestor', oid, base);
  console.log('verified', repo, ref, task, target, oid);
}

async function checkStatus() {
  checkIdentity();
  git(candidate, 'merge-base', '--is-ancestor', base, head);
  const diff = git(candidate, 'diff', '--ignore-submodules=none', '--no-renames', '--raw', '-z', base, head);
  requireCheck(/^:100644 100644 [a-f0-9]+ [a-f0-9]+ M\0docs\/STATUS\.md\0$/.test(diff),
    'expected a regular STATUS file as the entire diff');
  requireCheck(/^[\w.-]+\/[\w.-]+$/.test(repo), 'pin STATUS_REPO to owner/repo');
  const order = orders + '/' + task + '.md';
  for (const file of [order, suite]) {
    requireCheck(file && git(trusted, 'ls-tree', '-z', base, '--', ':(literal)' + file).startsWith('100644 blob '),
      'missing regular file at base: ' + file);
  }
  const spec = git(trusted, 'show', base + ':' + order);
  requireCheck(/^Kind: normal *$/m.test(spec) && !/^(Kind: *(risk|money)|.*waiver:|Large diff:)/im.test(spec),
    'status requires a normal order');
  for (const ref of mergedRefs()) verifyPr(ref);

  process.chdir(trusted);
  process.env.STATUS_BOARD_PATH = join(candidate, board);
  const testFile = trusted + suite;
  let passed = 0;
  let failed = false;
  for await (const { type, data } of run({ files: [testFile] })) {
    if (type === 'test:fail' || data.skip || data.todo) {
      console.error('failed or skipped board test:', data.name);
      failed = true;
    }
    if (type !== 'test:pass') continue;
    if (data.file && resolve(data.file) === testFile && data.details.type !== 'suite' && data.name !== testFile) passed++;
  }
  requireCheck(!failed && passed > 0, 'board tests failed or incomplete');
  checkIdentity();
  console.log(suite + ': ' + passed + ' passed');
}

checkStatus().catch((error) => {
  console.error('STATUS blocked:', error.message);
  process.exitCode = 1;
});
