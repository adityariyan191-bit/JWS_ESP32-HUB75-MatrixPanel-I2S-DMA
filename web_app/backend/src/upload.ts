import crypto from 'node:crypto';
import fs from 'node:fs';
import fsp from 'node:fs/promises';
import path from 'node:path';
import Busboy from 'busboy';
import type { Request } from 'express';

export interface ParsedUpload {
  fields: Record<string, string>;
  file?: {
    originalName: string;
    storedName: string;
    fullPath: string;
    sizeBytes: number;
    sha256: string;
  };
}

export function parseMultipartUpload(
  req: Request,
  destDir: string,
  allowedExtensions: string[],
  maxBytes = 100 * 1024 * 1024,
): Promise<ParsedUpload> {
  return new Promise((resolve, reject) => {
    const fields: Record<string, string> = {};
    let fileResult: ParsedUpload['file'] | undefined;
    let filePromise: Promise<void> | undefined;
    let failed = false;

    const busboy = Busboy({
      headers: req.headers,
      limits: { files: 1, fileSize: maxBytes },
    });

    busboy.on('field', (name, val) => {
      fields[name] = val;
    });

    busboy.on('file', (_fieldname, stream, info) => {
      const originalName = path.basename(info.filename || 'upload.bin');
      const ext = path.extname(originalName).toLowerCase();
      if (!allowedExtensions.includes(ext)) {
        failed = true;
        stream.resume();
        reject(new Error(`Ekstensi tidak diizinkan (${ext}). Wajib: ${allowedExtensions.join(', ')}`));
        return;
      }

      const storedName = `${Date.now()}-${crypto.randomBytes(6).toString('hex')}${ext}`;
      const fullPath = path.join(destDir, storedName);
      const hash = crypto.createHash('sha256');
      let sizeBytes = 0;
      const out = fs.createWriteStream(fullPath);

      filePromise = new Promise<void>((resFile, rejFile) => {
        stream.on('data', (chunk: Buffer) => {
          sizeBytes += chunk.length;
          hash.update(chunk);
        });
        stream.on('limit', async () => {
          out.destroy();
          await fsp.rm(fullPath, { force: true });
          rejFile(new Error(`Ukuran file melebihi batas ${(maxBytes / (1024 * 1024)).toFixed(0)} MB`));
        });
        stream.on('error', rejFile);
        out.on('error', rejFile);
        out.on('finish', () => {
          fileResult = {
            originalName,
            storedName,
            fullPath,
            sizeBytes,
            sha256: hash.digest('hex'),
          };
          resFile();
        });
        stream.pipe(out);
      });
    });

    busboy.on('error', (err) => {
      if (!failed) reject(err);
    });

    busboy.on('finish', async () => {
      if (failed) return;
      try {
        if (filePromise) await filePromise;
        resolve({ fields, file: fileResult });
      } catch (err) {
        reject(err);
      }
    });

    req.pipe(busboy);
  });
}
