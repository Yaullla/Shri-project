// Non-mutating readiness check. No credentials, user IDs or raw Telegram errors are returned.
export default async function handler(req,res){
res.setHeader('Cache-Control','no-store');
if(req.method!=='GET')return res.status(405).json({ok:false});
const token=process.env.TELEGRAM_BOT_TOKEN;
if(!token)return res.status(503).json({ok:false,stage:'secret_missing'});
async function tg(method,body){const r=await fetch('https://api.telegram.org/bot'+token+'/'+method,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(body),signal:AbortSignal.timeout(8000)});const j=await r.json();return j.ok?j.result:null}
try{
const me=await tg('getMe',{});
if(!me)return res.status(502).json({ok:false,stage:'bot_auth_failed'});
if(me.username?.toLowerCase()!=='radmirelio_bot')return res.status(409).json({ok:false,stage:'unexpected_bot'});
const chat=await tg('getChat',{chat_id:'@radmirror'});
if(!chat||chat.type!=='channel'||chat.username?.toLowerCase()!=='radmirror')return res.status(409).json({ok:false,stage:'channel_unavailable'});
const m=await tg('getChatMember',{chat_id:chat.id,user_id:me.id});
const canPost=m?.status==='creator'||(m?.status==='administrator'&&m?.can_post_messages===true);
return res.json({ok:canPost,bot:'@radmirelio_bot',channel:'@radmirror',canPost,publisherKeyConfigured:typeof process.env.GONZO_PUBLISH_KEY==='string'&&process.env.GONZO_PUBLISH_KEY.length>=24});
}catch{return res.status(502).json({ok:false,stage:'connection_failed'})}}
