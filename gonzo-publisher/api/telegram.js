import { timingSafeEqual } from 'node:crypto';
const CHANNEL='@radmirror', BOT='radmirelio_bot';
const MEDIA_HOSTS=new Set(['static.metricool.com','sanka-wellness.vercel.app']);
const validUrl=(s)=>{try{const u=new URL(s);return u.protocol==='https:'&&!u.username&&!u.password&&u.href.length<=2048}catch{return false}};
const equal=(a,b)=>{const x=Buffer.from(a||''),y=Buffer.from(b||'');return x.length===y.length&&timingSafeEqual(x,y)};
export default async function handler(req,res){
 res.setHeader('Cache-Control','no-store');
 if(req.method!=='POST')return res.status(405).json({ok:false,error:'POST required'});
 const token=process.env.TELEGRAM_BOT_TOKEN,key=process.env.GONZO_PUBLISH_KEY;
 if(!token||!key||key.length<24)return res.status(503).json({ok:false,error:'Server secrets not configured'});
 if(!equal(req.headers.authorization,'Bearer '+key))return res.status(401).json({ok:false,error:'Unauthorized'});
 const data=req.body||{};
 async function tg(method,body){const r=await fetch('https://api.telegram.org/bot'+token+'/'+method,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(body),signal:AbortSignal.timeout(25000)});const j=await r.json();if(!j.ok)throw new Error('Telegram API rejected '+method+' ('+(j.error_code||r.status)+')');return j.result}
 try{
 const me=await tg('getMe',{});
 if(me.username?.toLowerCase()!==BOT)return res.status(409).json({ok:false,error:'Unexpected bot identity'});
 const chat=await tg('getChat',{chat_id:CHANNEL});
 if(chat.type!=='channel'||chat.username?.toLowerCase()!=='radmirror')return res.status(409).json({ok:false,error:'Unexpected channel'});
 const member=await tg('getChatMember',{chat_id:chat.id,user_id:me.id});
 const canPost=member.status==='creator'||(member.status==='administrator'&&member.can_post_messages===true);
 if(data.action==='check')return res.json({ok:true,bot:me.username,channel:chat.title,username:chat.username,canPost});
 if(data.action!=='publish')return res.status(400).json({ok:false,error:'Unsupported action'});
 if(!canPost)return res.status(403).json({ok:false,error:'Bot cannot post to channel'});
 const text=typeof data.text==='string'?data.text.trim():'',type=data.type||'text';
 if(!['text','video','photo'].includes(type)||!text||text.length>(type==='text'?4096:1024))return res.status(400).json({ok:false,error:'Invalid text or format'});
 const body={chat_id:chat.id};
 if(data.link){if(!validUrl(data.link))return res.status(400).json({ok:false,error:'Invalid button link'});body.reply_markup={inline_keyboard:[[{text:String(data.button||'Открыть проект').slice(0,64),url:data.link}]]}}
 let method='sendMessage';
 if(type==='text'){body.text=text;body.link_preview_options={is_disabled:true}}
 else{if(!validUrl(data.media)||!MEDIA_HOSTS.has(new URL(data.media).hostname))return res.status(400).json({ok:false,error:'Use approved media host'});method=type==='video'?'sendVideo':'sendPhoto';body[type]=data.media;body.caption=text;if(type==='video')body.supports_streaming=true}
 const result=await tg(method,body);
 return res.json({ok:true,messageId:result.message_id,url:'https://t.me/radmirror/'+result.message_id});
 }catch(e){return res.status(502).json({ok:false,error:e.message.startsWith('Telegram API rejected')?e.message:'Telegram connection failed'})}
}
