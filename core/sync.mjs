// Copies the rules engine and protocol from a checkout of the web version, unchanged:
//   node sync.mjs ../../ronin-mahjong
// Never edit core/vendor by hand. Every player in a game replays the same event log through this
// code, so a phone that runs different code from the browsers would drift out of sync with them.
import { cpSync, existsSync, mkdirSync, rmSync, writeFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const FILES = [
  'bots/bot.ts',
  'engine/hand.ts',
  'engine/rules.ts',
  'engine/tiles.ts',
  'engine/yaku.ts',
  'game/actions.ts',
  'game/helpers.ts',
  'game/reducer.ts',
  'game/settle.ts',
  'game/types.ts',
  'net/bus.ts',
  'net/local.ts',
  'net/mesh.ts',
  'protocol/sra.ts',
  'session/client.ts',
  'session/decider.ts',
  'session/human.ts',
  'test-support/rig.ts',
];

const web = resolve(process.argv[2] ?? join(dirname(fileURLToPath(import.meta.url)), '../../ronin-mahjong'));
if (!existsSync(join(web, 'src/game/reducer.ts'))) {
  console.error(`No web version at ${web}. Usage: node sync.mjs <path to ronin-mahjong>`);
  process.exit(1);
}
const vendor = fileURLToPath(new URL('./vendor', import.meta.url));
rmSync(vendor, { recursive: true, force: true });
for (const f of FILES) {
  mkdirSync(dirname(join(vendor, f)), { recursive: true });
  cpSync(join(web, 'src', f), join(vendor, f));
}
const commit = execFileSync('git', ['-C', web, 'rev-parse', 'HEAD'], { encoding: 'utf8' }).trim();
writeFileSync(join(vendor, 'VERSION'), `${commit}\n`);
console.log(`Copied ${FILES.length} files from ${web} at ${commit.slice(0, 7)}`);
