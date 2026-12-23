import { mkdir, readFile, writeFile, rm } from 'node:fs/promises';
const url = (process.env.PIMC_SUPABASE_URL || '').trim().replace(/\/+$/, '');
const key = (process.env.PIMC_SUPABASE_PUBLISHABLE_KEY || '').trim();
const validation = (process.env.PIMC_PI_VALIDATION_KEY || '').trim();
if (!/^https:\/\/[a-z0-9-]+\.supabase\.co$/i.test(url) ||
    !/^sb_publishable_[A-Za-z0-9_-]+$/.test(key)) {
  throw new Error('Configure PIMC_SUPABASE_URL e PIMC_SUPABASE_PUBLISHABLE_KEY (somente sb_publishable_).');
}
if (validation && (!/^[A-Za-z0-9._+=\/-]+$/.test(validation) || /^(sb_secret_|sb_publishable_|eyJ|ghp_|github_pat_)/.test(validation))) {
  throw new Error('Confirme a chave de validação de domínio Pi; não use credenciais de API.');
}
const template = await readFile('site/index.html','utf8');
const config = JSON.stringify({url,key}).replace(/</g,'\\u003c');
if (!template.includes('/* PIMC_PUBLIC_CONFIG */ null')) throw new Error('Marcador de configuração ausente');
const html = template.replace('/* PIMC_PUBLIC_CONFIG */ null', config);
await rm('dist', {recursive:true,force:true});
await mkdir('dist');
await writeFile('dist/index.html', html);
if (validation) await writeFile('dist/validation-key.txt', validation);
console.log('Build concluído. Apenas arquivos públicos em dist/.');
