// Run a CLI with inherited streams. A timeout must also stop the CLI's workers.
import { spawn } from 'node:child_process';

const [, , budget, command, ...args] = process.argv;
// Shell routing starts the clock before Git. Include wrapper startup in that budget.
const ms = budget?.startsWith('--deadline=')
  ? Number(budget.slice('--deadline='.length)) - Number(process.hrtime.bigint() / 1000000n)
  : Number(budget);
if (!Number.isSafeInteger(ms) || ms <= 0 || ms > 2147483647) {
  console.error('Invalid or exhausted time budget');
  process.exit(2);
}

const child = spawn(command, args, { detached: true, stdio: 'inherit' });
function stop(code) {
  process.exitCode = code;
  if (!child.pid) return;
  try {
    process.kill(-child.pid, 'SIGKILL');
  } catch (error) {
    if (error.code !== 'ESRCH') throw error;
  }
}

const timer = setTimeout(() => {
  console.error(command + ' timed out after ' + ms + 'ms');
  stop(124);
}, ms);
process.once('SIGINT', () => stop(130));
process.once('SIGTERM', () => stop(143));
process.once('SIGHUP', () => stop(129));
child.once('error', (error) => {
  console.error(error.message);
  process.exitCode = 2;
});
child.once('exit', (code) => {
  // The CLI can exit before its workers. Reap the remaining group at the same boundary.
  stop(process.exitCode ?? code ?? 2);
});
child.once('close', (code) => {
  clearTimeout(timer);
  process.exitCode ??= code ?? 2;
});
