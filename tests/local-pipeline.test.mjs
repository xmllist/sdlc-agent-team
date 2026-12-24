import assert from 'node:assert/strict';
import { execFileSync, spawnSync } from 'node:child_process';
import { appendFileSync, chmodSync, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';

const bootstrap = fileURLToPath(new URL('../kit/bootstrap.sh', import.meta.url));
const row = '| M1-T1 Task | registered | r1 | — |';
const merged = '| M1-T1 Task | merged | r1 | #17 |';
const board = (line) => '<!-- status-board:start -->\n' + line + '\n<!-- status-board:end -->\n';
const order = '# Order M1-T1 — Task\nKind: normal\nBase: main\n\n## AC\n- Ship it\n';
const verdict = { summary: 'OK', findings: [], ac_coverage: [{ ac: 'AC1: Ship it', status: 'covered', evidence: 'diff' }], not_checked: [] };

function fixture(t, config = '', risk = false, slowGit = false) {
  const root = mkdtempSync(join(tmpdir(), 'kit-local-'));
  t.after(() => rmSync(root, { recursive: true, force: true }));
  const base = join(root, 'base');
  const work = join(root, 'candidate');
  const bin = join(root, 'bin');
  mkdirSync(bin);
  const git = (cwd, ...args) => execFileSync('git', ['-C', cwd, ...args], { encoding: 'utf8' }).trim();
  function commit(cwd) {
    git(cwd, 'add', '-A');
    git(cwd, '-c', 'user.name=Test', '-c', 'user.email=test@example.org', 'commit', '-qm', 'docs(M1-T1): board');
    return git(cwd, 'rev-parse', 'HEAD');
  }
  git(root, 'init', '-q', '-b', 'main', base);
  execFileSync(bootstrap, [base]);
  if (slowGit) {
    const pipeline = join(base, '.review/pipeline.sh');
    writeFileSync(pipeline, readFileSync(pipeline, 'utf8').replace('status_budget_ms=30000', 'status_budget_ms=4000'));
    const gitPath = execFileSync('which', ['git'], { encoding: 'utf8' }).trim();
    writeFileSync(join(bin, 'git'), [
      '#!/bin/sh',
      'case "$*" in *"$STALL"*) echo stalled >> "$TRACE"; sleep 9;; esac',
      'exec "' + gitPath + '" "$@"',
    ].join('\n'), { mode: 0o755 });
  }
  if (risk) appendFileSync(join(base, '.review/risk-tasks.txt'), '\nM1-T1\n');
  appendFileSync(join(base, '.review/config.env'), '\nSTATUS_REPO=example/kit\nSTATUS_TEST_FILE=scripts/board.test.mjs\n' + config);
  writeFileSync(join(base, 'docs/orders/M1-T1.md'), order);
  writeFileSync(join(base, 'docs/STATUS.md'), board(row));
  mkdirSync(join(base, 'scripts'));
  writeFileSync(join(base, 'scripts/board.test.mjs'), [
    'import { test } from "node:test";',
    'import { appendFileSync, readFileSync } from "node:fs";',
    'test("trusted board", () => {',
    '  appendFileSync(process.env.TRACE, "suite\\n");',
    '  const board = readFileSync(process.env.STATUS_BOARD_PATH, "utf8");',
    '  if (!board.includes("merged | r1 | #17")) throw Error("candidate board missing");',
    '  if (process.env.FAIL_TEST) throw Error("board failed");',
    '});',
  ].join('\n'));
  const oid = commit(base);
  git(root, 'clone', '-q', base, work);
  const trace = join(root, 'trace');
  const pr = { number: 17, title: 'feat(M1-T1): ship', state: 'MERGED', baseRefName: 'main', mergeCommit: { oid } };
  function stub(name, script) {
    const path = join(bin, name);
    writeFileSync(path, '#!/bin/sh\nset -eu\necho ' + name + ' >> "$TRACE"\n' + script);
    chmodSync(path, 0o755);
  }
  stub('gh', 'test "$1 $2 $3" = "pr view 17"\ncase "$*" in *"--repo github.com/example/kit "*) ;; *) exit 1;; esac\ncat "$RESPONSE"\n');
  stub('codex', 'cat >/dev/null\nwhile [ "$1" != -o ]; do shift; done\nsleep "$DELAY"\necho "$ANSWER" > "$2"\n');
  stub('claude', 'exit 2\n');
  function run({ data = pr, env = {} } = {}) {
    writeFileSync(trace, '');
    writeFileSync(join(root, 'response'), JSON.stringify(data));
    const result = spawnSync('.review/pipeline.sh', ['M1-T1', work], {
      cwd: base, encoding: 'utf8', timeout: 15000,
      env: { ...process.env, PATH: bin + ':' + process.env.PATH, TRACE: trace, RESPONSE: join(root, 'response'),
        ANSWER: JSON.stringify(verdict), DELAY: '0', PIPELINE_COMMIT: '0', ...env },
    });
    assert.ifError(result.error);
    return { code: result.status, output: result.stdout + result.stderr, calls: readFileSync(trace, 'utf8').trim() };
  }
  function update(content = board(merged)) {
    writeFileSync(join(work, 'docs/STATUS.md'), content);
    return commit(work);
  }
  return { base, work, pr, run, update, commit, stub };
}

test('one merged row verifies GitHub and runs only the trusted board suite', (t) => {
  const f = fixture(t);
  const head = f.update();
  const result = f.run();
  assert.equal(result.code, 0, result.output);
  assert.equal(result.calls, 'gh\nsuite');
  assert.match(result.output, /result: pass \(status\)/);
  assert.ok(result.output.includes(head) && result.output.includes(f.pr.mergeCommit.oid));
  assert.ok(!existsSync(join(f.work, 'docs/review')));
});

test('wrong or stale PR evidence blocks before tests and review', (t) => {
  const f = fixture(t);
  const candidate = f.update();
  for (const change of [
    { number: 18 }, { title: 'feat(M1-T11): wrong task' }, { state: 'OPEN' },
    { baseRefName: 'other' }, { mergeCommit: { oid: candidate } }, { mergeCommit: null },
  ]) {
    const result = f.run({ data: { ...f.pr, ...change } });
    assert.notEqual(result.code, 0, result.output);
    assert.equal(result.calls, 'gh');
  }
});

test('board test failure and unrelated row edits cannot pass as status', (t) => {
  const f = fixture(t);
  f.update();
  const failed = f.run({ env: { FAIL_TEST: '1' } });
  assert.notEqual(failed.code, 0, failed.output);
  assert.equal(failed.calls, 'gh\nsuite');
  for (const content of [board(merged.replace('r1', 'r2')), board(merged.replace('Task', 'Other')), board(merged) + 'extra\n']) {
    f.update(content);
    const result = f.run();
    assert.notEqual(result.code, 0, result.output);
    assert.equal(result.calls, '');
  }
});

test('mixed and risk changes keep their existing review requirements', (t) => {
  const f = fixture(t);
  writeFileSync(join(f.work, 'guide.md'), 'Read this\n');
  f.update();
  const mixed = f.run();
  assert.equal(mixed.code, 0, mixed.output);
  assert.equal(mixed.calls, 'codex');
  assert.match(mixed.output, /review_ms=\d+/);
  const risky = fixture(t, '', true);
  risky.update();
  const blocked = risky.run();
  assert.notEqual(blocked.code, 0);
  assert.match(blocked.output, /INFO tier: risk/);
  assert.equal(blocked.calls, '');
});

test('review timeout blocks without recording a verdict', (t) => {
  const f = fixture(t, "STATUS_REPO=''\nREVIEW_TIMEOUT_SECONDS=1\n");
  f.update();
  const result = f.run({ env: { DELAY: '3' } });
  assert.notEqual(result.code, 0, result.output);
  assert.match(result.output, /timeout|timed out/i);
  assert.ok(!existsSync(join(f.work, 'docs/review/M1-T1-r1.json')));
});

test('missing regression files are reported together before tests run', (t) => {
  const f = fixture(t, 'INTENT_REQUIRED=0\nDESIGN_REQUIRED=0\nPLAN_REQUIRED=0\nLINT_CMD=""\nFORMAT_CMD=""\nTYPECHECK_CMD=""\nTEST_CMD=false\n');
  writeFileSync(join(f.work, 'feature.js'), 'export const n = 1;\n');
  appendFileSync(join(f.work, 'docs/orders/M1-T1.md'),
    '\n## AC tests\n- AC1: scripts/board.test.mjs :: trusted board\n\n## Regressions\n- first.test.js\n- second.test.js\n');
  f.commit(f.work);
  const result = f.run();
  assert.notEqual(result.code, 0, result.output);
  assert.match(result.output, /first\.test\.js/);
  assert.match(result.output, /second\.test\.js/);
  assert.equal(result.calls, '');
});

test('preflight and proof independently require a test mapping for every order AC', (t) => {
  const f = fixture(t, [
    'INTENT_REQUIRED=0', 'DESIGN_REQUIRED=0', 'PLAN_REQUIRED=0',
    'LINT_CMD=""', 'FORMAT_CMD=""', 'TYPECHECK_CMD=""',
    'TEST_CMD=\'env -u NODE_TEST_CONTEXT node --test --test-reporter=junit --test-reporter-destination="$REPORT_DIR/junit.xml"\'',
  ].join('\n'));
  const candidate = join(f.work, 'docs/orders/M1-T1.md');
  appendFileSync(candidate, '- Reject negatives\n\n## AC tests\n- AC1: double.test.mjs :: double positive\n');
  writeFileSync(join(f.work, 'double.test.mjs'), [
    'import { test } from "node:test";',
    'import assert from "node:assert/strict";',
    'const double = n => n * 2;',
    'test("double positive", () => assert.equal(double(2), 4));',
  ].join('\n'));
  f.commit(f.work);
  for (const SKIP_PREFLIGHT of ['0', '1']) {
    const result = f.run({ env: { SKIP_PREFLIGHT } });
    assert.notEqual(result.code, 0, result.output);
    assert.match(result.output, SKIP_PREFLIGHT === '0' ? /preflight failed/ : /proof-check: fail 1\/1/);
    assert.match(result.output, /AC2/);
    assert.equal(result.calls, '');
  }
  appendFileSync(candidate, '- AC3: double.test.mjs :: double positive\n');
  f.commit(f.work);
  const extra = f.run();
  assert.match(extra.output, /AC3/);
  assert.notEqual(extra.code, 0, extra.output);
});

test('review rejects incomplete AC coverage before recording a round', (t) => {
  const f = fixture(t);
  appendFileSync(join(f.work, 'docs/orders/M1-T1.md'), '- Document it\n');
  f.commit(f.work);
  const incomplete = f.run();
  assert.notEqual(incomplete.code, 0, incomplete.output);
  assert.equal(incomplete.calls, 'codex');
  assert.ok(!existsSync(join(f.work, 'docs/review/M1-T1-r1.json')));
  const answer = { ...verdict, ac_coverage: [
    ...verdict.ac_coverage, { ac: 'AC2: Document it', status: 'covered', evidence: 'guide.md' },
  ] };
  const valid = f.run({ env: { ANSWER: JSON.stringify(answer) } });
  assert.equal(valid.code, 0, valid.output);
});

test('gate checks each reviewer against the order and waives only partial coverage', (t) => {
  const f = fixture(t);
  appendFileSync(join(f.work, 'docs/orders/M1-T1.md'), '- Document it\n');
  const head = f.commit(f.work);
  for (const root of [f.base, f.work]) mkdirSync(join(root, 'docs/review'), { recursive: true });
  const second = { ac: 'AC2: Document it', status: 'covered', evidence: 'guide.md' };
  function record(tool, entries) {
    const name = tool === 'codex' ? 'M1-T1-r1.json' : 'M1-T1-claude-r1.json';
    writeFileSync(join(f.work, 'docs/review', name), JSON.stringify({
      ...verdict, reviewer: { tool }, head, round: 1, ac_coverage: [...verdict.ac_coverage, ...entries],
    }));
  }
  const gate = () => spawnSync('.review/gate.sh', ['M1-T1', f.work, 'risk'], { cwd: f.base }).status;
  record('codex', [second]);
  record('claude', [{ ...second, status: 'partial' }]);
  assert.equal(gate(), 1);
  writeFileSync(join(f.base, 'docs/review/M1-T1-owner.md'), 'Waived AC: AC2 "Document it"\n');
  assert.equal(gate(), 0);
  for (const invalid of [[], [{ ...second, status: 'missing' }], [{ ...second, status: 'ok' }],
    [{ ...second, evidence: ' ' }], [second, { ...second, ac: 'AC3: invented' }]]) {
    record('claude', invalid);
    assert.equal(gate(), 1, JSON.stringify(invalid));
  }
});

test('a single fenced reviewer response is accepted and multiple responses block', (t) => {
  const f = fixture(t, "STATUS_REPO=''\n");
  f.update();
  const answer = JSON.stringify(verdict);
  const extra = f.run({ env: { ANSWER: answer + '\n' + answer } });
  assert.notEqual(extra.code, 0, extra.output);
  assert.ok(!existsSync(join(f.work, 'docs/review/M1-T1-r1.json')));
  const valid = f.run({ env: { ANSWER: '```json\n' + answer + '\n```' } });
  assert.equal(valid.code, 0, valid.output);
  assert.equal(valid.calls, 'codex');
});

test('an executable status file or a missing trusted suite cannot take the fast route', (t) => {
  const f = fixture(t, "STATUS_TEST_FILE='missing.test.mjs'\n");
  f.update();
  const missing = f.run();
  assert.notEqual(missing.code, 0, missing.output);
  assert.equal(missing.calls, '');
  const g = fixture(t);
  chmodSync(join(g.work, 'docs/STATUS.md'), 0o755);
  g.update();
  const mode = g.run();
  assert.notEqual(mode.code, 0, mode.output);
  assert.equal(mode.calls, '');
});

test('progress receives one content review and whitespace errors stop before review', (t) => {
  const f = fixture(t);
  f.update(board(row.replace('registered', 'in-review') + '  '));
  const dirty = f.run();
  assert.notEqual(dirty.code, 0, dirty.output);
  assert.equal(dirty.calls, '');
  f.update(board(row.replace('registered', 'in-review')));
  const progress = f.run();
  assert.equal(progress.code, 0, progress.output);
  assert.equal(progress.calls, 'codex');
  assert.equal(progress.output.match(/gate_ms=/g).length, 1);
});

test('STATUS stops slow routing and whitespace checks within the shared deadline', (t) => {
  const f = fixture(t, '', false, true);
  f.update();
  for (const STALL of ['diff --no-renames --name-only', 'diff --check']) {
    const start = performance.now();
    const result = f.run({ env: { STALL } });
    assert.notEqual(result.code, 0, result.output);
    assert.equal(result.calls, 'stalled', result.output);
    assert.match(result.output, /timed out/);
    assert.ok(performance.now() - start < 7500);
  }
});

test('the user can select a model per step and verify the reviewer actually invoked', (t) => {
  const f = fixture(t, 'BUILD_MODEL=builder-a\nDESIGN_MODEL=architect-b\n');
  const select = (step) => execFileSync('.review/model.sh', [step], { cwd: f.base, encoding: 'utf8' }).trim();
  assert.equal(select('build'), 'builder-a');
  assert.equal(select('design'), 'architect-b');
  const vendor = (step, env) => execFileSync('.review/model.sh', [step, '--vendor'], {
    cwd: f.base, encoding: 'utf8', env: { ...process.env, ...env },
  }).trim();
  assert.equal(vendor('risk-review', { RISK_REVIEW_MODEL: 'anthropic/claude-sonnet' }), 'anthropic');
  assert.equal(vendor('second-review', { SECOND_REVIEW_MODEL: 'claude-opus' }), 'anthropic');
  assert.equal(vendor('risk-review', { RISK_REVIEW_MODEL: 'glm/glm-5.3' }), 'zai');
  f.stub('codex', 'cat >/dev/null\nwhile [ "$1" != -m ]; do shift; done\ntest "$2" = docs-reviewer\nwhile [ "$1" != -o ]; do shift; done\necho "$ANSWER" > "$2"\n');
  f.update(board(row.replace('registered', 'in-review')));
  const result = f.run({ env: { DOCS_REVIEW_MODEL: 'docs-reviewer', CODEX_MODEL: 'other' } });
  assert.equal(result.code, 0, result.output);
  assert.match(result.output, /\[docs-reviewer\]/);
});

test('GLM requests use the pinned docs model and configured transport', (t) => {
  const f = fixture(t);
  f.update(board(row.replace('registered', 'in-review')));
  f.stub('python3', 'cat >/dev/null\ntest "$3" = glm/glm-5.3-flash\ntest "$5" = 90\necho "$ANSWER"\n');
  const env = { DOCS_REVIEW_MODEL: 'glm/glm-5.3-flash', REVIEW_TRANSPORT: '9router', DOCS_REVIEW_TIMEOUT_SECONDS: '90' };
  const result = f.run({ env });
  assert.equal(result.code, 0, result.output);
  assert.equal(result.calls, 'python3');
  assert.match(result.output, /glm\/glm-5.3-flash/);
});

test('the router blocks a model substitution, a truncated response and missing ACs', () => {
  const adapter = fileURLToPath(new URL('../kit/.review/router-review.py', import.meta.url));
  execFileSync('python3', ['-I', '-B', '-c', `
import json, pathlib, runpy, sys
module = runpy.run_path(sys.argv[1])
schema = json.loads(pathlib.Path(sys.argv[1]).with_name('verdict.schema.json').read_text())
answer = sys.argv[2]
def check(model, finish, count):
    response = dict(model=model, choices=[dict(finish_reason=finish, message=dict(content=answer))])
    return module['verdict'](response, 'glm/glm-5.3', count, schema)
assert check('glm-5.3', 'stop', 1)['summary'] == 'OK'
for args in [('other', 'stop', 1), ('glm-5.3', 'length', 1), ('glm-5.3', 'stop', 2)]:
    try:
        check(*args)
    except ValueError:
        continue
    raise AssertionError(args)
`, adapter, JSON.stringify(verdict)]);
});

test('two independent processes spend the same deadline', () => {
  const wrapper = fileURLToPath(new URL('../kit/.review/bounded.mjs', import.meta.url));
  const deadline = '--deadline=' + (Number(process.hrtime.bigint() / 1000000n) + 2500);
  const wait = () => spawnSync(process.execPath, [wrapper, deadline, 'sleep', '1.5'], { encoding: 'utf8' });
  assert.equal(wait().status, 0);
  const second = wait();
  assert.equal(second.status, 124, second.stderr);
});

test('only a dispatcher waiver replaces a mapping and unknown AC rows always block', (t) => {
  const f = fixture(t, [
    'INTENT_REQUIRED=0', 'DESIGN_REQUIRED=0', 'PLAN_REQUIRED=0',
    'LINT_CMD=""', 'FORMAT_CMD=""', 'TYPECHECK_CMD=""',
    'TEST_CMD=\'env -u NODE_TEST_CONTEXT node --test --test-reporter=junit --test-reporter-destination="$REPORT_DIR/junit.xml"\'',
  ].join('\n'));
  const candidate = join(f.work, 'docs/orders/M1-T1.md');
  const owner = 'docs/review/M1-T1-owner.md';
  const answer = JSON.stringify({ ...verdict, ac_coverage: [
    ...verdict.ac_coverage, { ac: 'AC2: Reject negatives', status: 'covered', evidence: 'double.test.mjs' },
  ] });
  function propose(rows) {
    writeFileSync(candidate, order + '- Reject negatives\n' + (rows && '\n## AC tests\n' + rows));
    writeFileSync(join(f.work, 'double.test.mjs'), 'import { test } from "node:test";\ntest("double positive", () => {});\n');
    f.commit(f.work);
  }
  const check = (code, found) => {
    for (const SKIP_PREFLIGHT of ['0', '1']) {
      const result = f.run({ env: { SKIP_PREFLIGHT, ANSWER: answer } });
      execFileSync('git', ['-C', f.work, 'clean', '-fdq', 'docs/review']);
      assert.equal(result.code === 0, code === 0, result.output);
      assert.match(result.output, found[SKIP_PREFLIGHT]);
    }
  };
  const mapped = '- AC1: double.test.mjs :: double positive\n';
  mkdirSync(join(f.work, 'docs/review'), { recursive: true });
  writeFileSync(join(f.work, owner), 'Proof waiver: AC2\n');
  propose(mapped);
  check(1, [/row for: AC2/, /ac-unmapped/]);

  mkdirSync(join(f.base, 'docs/review'), { recursive: true });
  writeFileSync(join(f.base, owner), 'Proof waiver: AC1\t\nProof waiver: AC2\t\nProof waiver: AC3\n');
  f.commit(f.base);
  execFileSync('git', ['-C', f.work, 'fetch', '-q', 'origin']);
  execFileSync('git', ['-C', f.work, 'reset', '-q', '--hard', 'origin/main']);
  propose(mapped);
  check(0, [/result: pass/, /result: pass/]);
  propose('');
  check(0, [/result: pass/, /result: pass/]);
  propose(mapped + mapped.replace('AC1', 'AC3'));
  check(1, [/not in the order: AC3/, /ac-unknown/]);
});

test('GLM reads its rules from the dispatcher commit and the summary shows provider usage', (t) => {
  const f = fixture(t);
  const head = execFileSync('git', ['-C', f.base, 'rev-parse', 'HEAD'], { encoding: 'utf8' }).trim();
  f.update(board(row.replace('registered', 'in-review')));
  f.stub('python3', [
    'cat >/dev/null', 'test "$(git -C "$7" rev-parse --show-toplevel)" = "$(git -C "$ROOT" rev-parse --show-toplevel)"',
    'test "$8" = "$COMMIT"', 'test "$9" = M1-T1',
    'echo "usage: prompt_tokens=12 completion_tokens=3 total_tokens=15" >&2', 'echo "$ANSWER"', '',
  ].join('\n'));
  const env = { DOCS_REVIEW_MODEL: 'glm/glm-5.3', REVIEW_TRANSPORT: '9router', ROOT: f.base, COMMIT: head };
  const result = f.run({ env });
  assert.equal(result.code, 0, result.output);
  assert.match(result.output, /^primary usage: prompt_tokens=12 completion_tokens=3 total_tokens=15$/m);
});

test('a verdict with an extra AC is not recorded and its provider usage is still reported', (t) => {
  const f = fixture(t);
  f.update(board(row.replace('registered', 'in-review')));
  f.stub('python3', 'cat >/dev/null\necho "usage: prompt_tokens=12 completion_tokens=3 total_tokens=15" >&2\necho "$ANSWER"\n');
  const answer = { ...verdict, ac_coverage: [
    ...verdict.ac_coverage, { ac: 'AC2: invented', status: 'covered', evidence: 'diff' },
  ] };
  const result = f.run({ env: { DOCS_REVIEW_MODEL: 'glm/glm-5.3', REVIEW_TRANSPORT: '9router', ANSWER: JSON.stringify(answer) } });
  assert.equal(result.code, 2, result.output);
  assert.match(result.output, /^primary usage: prompt_tokens=12 completion_tokens=3 total_tokens=15$/m);
  assert.ok(!existsSync(join(f.work, 'docs/review/M1-T1-r1.json')));
});
