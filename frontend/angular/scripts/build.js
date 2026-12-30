#!/usr/bin/env node

// Builds the app with the commit it was made from, which the header shows. Arguments are passed on to `ng build`.
const { execFileSync, spawnSync } = require('node:child_process');

function git(...args) {
  return execFileSync('git', args, { encoding: 'utf8' }).trim();
}

function readCommit() {
  try {
    // The short hash, followed by -dirty if tracked files have uncommitted changes
    const hash = git('describe', '--always', '--dirty', '--exclude=*');
    // The date of the commit, not of the build, so that building the same code again gives the same app
    const date = git('show', '--no-patch', '--format=%cs', 'HEAD');
    return `${hash} · ${date}`;
  } catch {
    console.warn('Could not read the commit from Git, so the app will show only its version.');
    return '';
  }
}

const { status } = spawnSync(
  process.execPath,
  [require.resolve('@angular/cli/bin/ng.js'), 'build', '--define', `BUILD_COMMIT=${JSON.stringify(readCommit())}`, ...process.argv.slice(2)],
  { stdio: 'inherit' }
);
process.exitCode = status ?? 1;
