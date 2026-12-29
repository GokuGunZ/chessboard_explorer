// Builds "Chessboard Test" from the current branch and installs it on the connected phone.
//   node scripts/test_app.mjs             build, then install if a phone is connected
//   node scripts/test_app.mjs --install   only install the last build
// The test app lives next to the released one, with its own data; a new build keeps them.
// Flutter: $FLUTTER, or the one in the PATH.
import { spawnSync } from 'node:child_process';
import { copyFileSync, existsSync, mkdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = dirname(dirname(fileURLToPath(import.meta.url)));
const win = process.platform === 'win32';
const apk = join(root, 'build/test_app/chessboard-test.apk');
const run = (command, options) => spawnSync(command[0], command.slice(1), { cwd: root, encoding: 'utf8', ...options });
const git = (...command) => run(['git', ...command]).stdout.trim();
const fail = (text) => { console.error(text); process.exit(1); };

if (!process.argv.includes('--install')) {
  const branch = git('branch', '--show-current') || 'detached', commit = git('rev-parse', '--short', 'HEAD');
  console.log(`building ${branch} ${commit}`);
  if (git('status', '--porcelain', '--untracked-files=no')) console.log('uncommitted changes are included');
  // The commit time grows, so each build can update the previous one
  const result = run([...(win ? ['cmd', '/c'] : []), process.env.FLUTTER || 'flutter', 'build', 'apk', '--release',
    '--target-platform', 'android-arm64', '-P', 'testApp=true', '--build-name', `1.0.0-${commit}`,
    '--build-number', git('log', '-1', '--format=%ct')], { stdio: 'inherit' });
  if (result.status !== 0) fail('Build failed.');
  mkdirSync(dirname(apk), { recursive: true });
  copyFileSync(join(root, 'build/app/outputs/flutter-apk/app-release.apk'), apk);
}
if (!existsSync(apk)) fail('No build yet: run without --install.');
console.log(`APK: ${apk}`);

const sdk = process.env.ANDROID_HOME || join(process.env.LOCALAPPDATA || '', 'Android', 'Sdk');
const adb = join(sdk, 'platform-tools', win ? 'adb.exe' : 'adb');
const phones = (run([adb, 'devices']).stdout ?? '').split('\n').slice(1)
  .map((line) => line.trim().split(/\s+/)).filter(([id, state]) => state === 'device' && !id.startsWith('emulator-'));
if (!phones.length) {
  console.log('No phone connected: connect it with USB debugging on and run with --install, or copy the APK to it.');
  process.exit(0);
}
for (const [id] of phones) {
  const result = run([adb, '-s', id, 'install', '-r', apk]);
  if (!result.stdout.includes('Success')) fail(`Install failed on ${id}: ${result.stdout}${result.stderr}`);
  console.log(`installed on ${id}`);
}
