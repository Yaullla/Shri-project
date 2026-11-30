// Portable static preview: node build-preview.mjs
// Only the existing browser demo and its licensed animation dependency are exported.
import { mkdir, readFile, writeFile, copyFile, rm } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { join } from 'node:path';
const root=fileURLToPath(new URL('.',import.meta.url));
const output=join(root,'dist');
await rm(output,{recursive:true,force:true});
await mkdir(join(output,'vendor'),{recursive:true});
let html=await readFile(join(root,'index.html'),'utf8');
if(!html.includes('<head>')||!html.includes('<body>'))throw Error('Unexpected prototype format');
html=html.replace('<head>','<head><meta name="robots" content="noindex,nofollow">');
html=html.replace('<body>','<body><div role="status" style="background:#edf2fa;color:#193251;padding:8px 14px;text-align:center;font:13px/1.4 system-ui">'+(process.env.SAM_CLOUD_UI_ENABLED==='1'?'Закрытый пилот. Личный кабинет и рабочая CRM подключены к базе. Витрина демонстрационная; реальные заказы, оплата и рассылки отключены.':'Техническая демонстрация. Только тестовые данные; реальные заказы и оплата недоступны.')+'</div>');
// One canonical entry point, including the Telegram SDK.
html=html.replace('</head>','<script src="https://telegram.org/js/telegram-web-app.js"><\/script></head>').replace('</body>','<script>try{const tg=window.Telegram?.WebApp;tg?.ready();tg?.expand();tg?.setHeaderColor("#f8f7f3");tg?.setBackgroundColor("#f8f7f3")}catch{}<\/script></body>');
await writeFile(join(output,'index.html'),html,'utf8');
for(const file of ['anime-4.5.0.min.js','anime-LICENSE.md']) await copyFile(join(root,'vendor',file),join(output,'vendor',file));
await mkdir(join(output,'marketing'),{recursive:true});
// Compatibility links preserve query and fragment, including Telegram launch data.
for(const [file,defaultHash] of [['marketing.html','#marketing'],['miniapp.html','']]){
 const redirect='<!doctype html><html lang="ru"><meta charset="utf-8"><meta name="robots" content="noindex,nofollow"><title>Самобранка</title><script>location.replace("/"+location.search+(location.hash||'+JSON.stringify(defaultHash)+'))<\/script><a href="/'+defaultHash+'">Открыть Самобранку</a></html>';
 await writeFile(join(output,file),redirect,'utf8');
}
for(const file of ['communities.json','campaign-new-year.txt'])await copyFile(join(root,'marketing',file),join(output,'marketing',file));
// Only the explicitly public key may enter the browser bundle; never a service key.
const cloudUrl=process.env.SAM_SUPABASE_URL||'',publicKey=process.env.SAM_SUPABASE_PUBLISHABLE_KEY||'';
const cloudEnabled=process.env.SAM_CLOUD_UI_ENABLED==='1';
if(cloudEnabled&&(!/^https:\/\/[a-z0-9]+\.supabase\.co$/.test(cloudUrl)||!/^sb_publishable_[A-Za-z0-9_-]+$/.test(publicKey)))throw Error('Invalid public cloud configuration');
await writeFile(join(output,'cloud-config.json'),JSON.stringify(cloudEnabled?{enabled:true,url:cloudUrl,key:publicKey}:{enabled:false})+'\n');
await writeFile(join(output,'robots.txt'),'User-agent: *\nDisallow: /\n');
console.log('Static preview prepared in dist; no server files or database included.');
