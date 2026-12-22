// Bundles src/main.ts into the page that the app runs in its hidden web view. It is a page and not
// a script because Xcode takes .js files in the project for source code.
import { build } from 'esbuild';
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const outfile = fileURLToPath(new URL('../RoninMahjong/Resources/Engine/ronin-core.html', import.meta.url));
const { outputFiles } = await build({
  entryPoints: [fileURLToPath(new URL('./src/main.ts', import.meta.url))],
  bundle: true,
  write: false,
  minify: true,
  format: 'iife',
  target: 'safari17',
  charset: 'utf8',
  legalComments: 'none',
});
const script = outputFiles[0].text.replaceAll('</script', '<\\/script');
const page = `<!DOCTYPE html>\n<html>\n<head><meta charset="utf-8"></head>\n<body><script>${script}</script></body>\n</html>\n`;
mkdirSync(dirname(outfile), { recursive: true });
writeFileSync(outfile, page);
console.log(`${outfile}: ${Math.round(page.length / 1024)} kB`);
