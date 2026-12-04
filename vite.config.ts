import { defineConfig, type Plugin } from 'vite';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT_DIR = path.dirname(fileURLToPath(import.meta.url));
const DATA_SRC_DIR = path.resolve(ROOT_DIR, 'data');

function copyDirRecursive(srcDir: string, destDir: string): void {
  if (!fs.existsSync(srcDir)) {
    return;
  }
  fs.mkdirSync(destDir, { recursive: true });
  const entries = fs.readdirSync(srcDir, { withFileTypes: true });
  for (const entry of entries) {
    const srcPath = path.join(srcDir, entry.name);
    const destPath = path.join(destDir, entry.name);
    if (entry.isDirectory()) {
      copyDirRecursive(srcPath, destPath);
    } else if (entry.isFile()) {
      fs.copyFileSync(srcPath, destPath);
    }
  }
}

function fenyinDataPlugin(): Plugin {
  let outDirResolved = path.resolve(ROOT_DIR, 'dist');

  return {
    name: 'fenyin-data-static-bridge',
    configResolved(config) {
      outDirResolved = path.resolve(ROOT_DIR, config.build.outDir);
    },
    configureServer(server) {
      server.middlewares.use('/data', (req, res, next) => {
        const rawUrl = req.url || '/';
        const cleanPathname = decodeURIComponent(rawUrl.split('?')[0] || '/');
        const relativePath = cleanPathname.replace(/^\/+/, '');
        const targetFile = path.resolve(DATA_SRC_DIR, relativePath);

        if (!targetFile.startsWith(DATA_SRC_DIR)) {
          res.statusCode = 403;
          res.end('Forbidden');
          return;
        }

        if (fs.existsSync(targetFile) && fs.statSync(targetFile).isFile()) {
          const ext = path.extname(targetFile).toLowerCase();
          if (ext === '.json') {
            res.setHeader('Content-Type', 'application/json; charset=utf-8');
          } else {
            res.setHeader('Content-Type', 'text/plain; charset=utf-8');
          }
          res.setHeader('Cache-Control', 'no-cache');
          fs.createReadStream(targetFile).pipe(res);
          return;
        }

        if (cleanPathname.endsWith('.json')) {
          res.statusCode = 404;
          res.setHeader('Content-Type', 'application/json; charset=utf-8');
          res.end(JSON.stringify({ error: 'Not found', path: relativePath }));
          return;
        }

        next();
      });
    },
    closeBundle() {
      const destDataDir = path.join(outDirResolved, 'data');
      copyDirRecursive(DATA_SRC_DIR, destDataDir);
    },
  };
}

export default defineConfig({
  plugins: [fenyinDataPlugin()],
  server: {
    port: 5173,
    strictPort: true,
  },
  build: {
    target: 'es2022',
    outDir: 'dist',
    sourcemap: false,
  },
});
