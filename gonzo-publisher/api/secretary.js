import {timingSafeEqual} from 'node:crypto';
import {classifyDraft,eligible} from '../lib/secretary.js';
function equal(a,b){const x=Buffer.from(typeof a==='string'?a:''),y=Buffer.from(b||'');return x.length===y.length&&timingSafeEqual(x,y)}
export default async function handler(req,res){
 res.setHeader('Cache-Control','no-store');
 if(req.method==='GET')return res.json({mode:'draft-only',webhookSecretConfigured:!!process.env.GONZO_WEBHOOK_SECRET,ownerConfigured:!!process.env.GONZO_OWNER_ID,allowlistConfigured:!!process.env.GONZO_TEST_CHAT_IDS,enabled:process.env.GONZO_SECRETARY_ENABLED==='true',autoReply:false,aiModel:false});
 if(req.method!=='POST')return res.status(405).end();
 const token=process.env.TELEGRAM_BOT_TOKEN,secret=process.env.GONZO_WEBHOOK_SECRET;
 const owner=process.env.GONZO_OWNER_ID||'',allowed=new Set((process.env.GONZO_TEST_CHAT_IDS||'').split(',').map(s=>s.trim()).filter(s=>/^\d+$/.test(s)));
 if(!secret||secret.length<32||!token||!/^\d+$/.test(owner)||!allowed.size||process.env.GONZO_SECRETARY_ENABLED!=='true')return res.status(503).json({ok:false,error:'Secretary disabled'});
 if(!equal(req.headers['x-telegram-bot-api-secret-token'],secret))return res.status(401).json({ok:false});
 const u=req.body;
 if(!u||typeof u!=='object'||!Number.isSafeInteger(u.update_id))return res.status(400).json({ok:false});
 const msg=u.business_message;
 if(!msg||!msg.business_connection_id||msg.chat?.type!=='private'||!allowed.has(String(msg.chat.id))||String(msg.from?.id)===owner||msg.from?.is_bot||msg.sender_business_bot)return res.json({ok:true});
 async function tg(method,body){const r=await fetch('https://api.telegram.org/bot'+token+'/'+method,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(body),signal:AbortSignal.timeout(8000)});const j=await r.json();if(!j.ok)throw new Error('Telegram API error');return j.result}
 try{
 const c=await tg('getBusinessConnection',{business_connection_id:msg.business_connection_id});
 if(!eligible(msg,c,owner,allowed))return res.json({ok:true});
 const {category,draft}=classifyDraft(msg.text);
 // Deliberately do not forward original messages, attachments, names, links, or identifiers.
 // Owner reviews the original in Telegram and copies the suggested reply manually.
 const note='GONZO Secretary • черновик\nКатегория: '+category+'\nСобытие: '+u.update_id+'\n\n'+(draft||'Требуется ручная обработка. Откройте исходный чат.')+'\n\nНичего не отправлено собеседнику.';
 await tg('sendMessage',{chat_id:Number(owner),text:note,link_preview_options:{is_disabled:true},protect_content:true});
 return res.json({ok:true});
 }catch{return res.status(502).json({ok:false,error:'Temporary processing failure'})}
}
