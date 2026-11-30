// No public client privileges. Cron authenticates with a private random header checked via service-only RPC.
const url=Deno.env.get("SUPABASE_URL")||"";
const service=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")||"";
const envToken=Deno.env.get("TELEGRAM_BOT_TOKEN")||"";
const response=(status:number,state:string)=>new Response(JSON.stringify({state}),{status,headers:{"Content-Type":"application/json","Cache-Control":"no-store"}});
async function rpc(name:string,body:Record<string,unknown>={}){
 const r=await fetch(url+"/rest/v1/rpc/"+name,{method:"POST",headers:{apikey:service,Authorization:"Bearer "+service,"Content-Type":"application/json"},body:JSON.stringify(body),redirect:"error",signal:AbortSignal.timeout(5000)});
 if(!r.ok)throw Error("Database operation failed");
 const raw=await r.text();return raw?JSON.parse(raw):null;
}
async function tg(token:string,method:string,body:Record<string,unknown>={}){
 const r=await fetch("https://api.telegram.org/bot"+token+"/"+method,{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify(body),redirect:"error",signal:AbortSignal.timeout(6000)});
 if(!r.ok)throw Error("Telegram operation failed");
 const j=await r.json();if(!j.ok)throw Error("Telegram operation failed");return j.result;
}
Deno.serve(async(req)=>{
 if(req.method!=="POST")return response(405,"method");
 const secret=req.headers.get("X-Sam-Worker")||"";
 if(!/^[a-f0-9]{64}$/.test(secret)||!service||!/^https:\/\/[a-z0-9]+\.supabase\.co$/.test(url))return response(403,"denied");
 try{
  if(await rpc("sam_worker_auth",{p_secret:secret})!==true)return response(403,"denied");
  const token=envToken||await rpc("sam_get_bot_token");
  if(typeof token!=="string"||!/^\d+:[A-Za-z0-9_-]+$/.test(token)){await rpc("sam_worker_report",{p_state:"bot_secret_missing"});return response(503,"bot_secret_missing");}
  let me;try{me=await tg(token,"getMe")}catch{await rpc("sam_worker_report",{p_state:"telegram_unavailable"});return response(503,"telegram_unavailable")}
  if(!me.is_bot||me.username?.toLowerCase()!=="samobrankalankabot"){await rpc("sam_worker_report",{p_state:"bot_identity"});return response(503,"bot_identity");}
  await rpc("sam_worker_report",{p_state:"ready"});
  for(let i=0;i<3;i++){
   const job=await rpc("sam_marketing_claim");
   if(job===null)return response(200,"idle");
   if(!/^[0-9a-f-]{36}$/.test(job.id))throw Error("Invalid job");
   let mid:number|null=null;
   try{
    const cid=job.chat_id,photo=job.photo_file_id,body=job.body;
    if(typeof cid!=="string"||!/^-([1-9]\d{0,15})$/.test(cid)||typeof body!=="string"||!body.length||body.length>(photo?1024:4096)||photo&&!/^[A-Za-z0-9_-]{1,500}$/.test(photo))throw Error("Invalid payload");
    const chat=await tg(token,"getChat",{chat_id:cid});
    if(String(chat.id)!==cid||!["group","supergroup","channel"].includes(chat.type))throw Error("Invalid chat");
    const member=await tg(token,"getChatMember",{chat_id:cid,user_id:me.id});
    if(chat.type==="channel"){
     if(member.status!=="creator"&&!(member.status==="administrator"&&member.can_post_messages===true))throw Error("Posting denied");
    }else{
     if(!["creator","administrator","member"].includes(member.status))throw Error("Posting denied");
     if(member.status==="member"&&(!chat.permissions?.can_send_messages||photo&&!chat.permissions?.can_send_photos))throw Error("Posting denied");
    }
    if(await rpc("sam_worker_can_send",{p_id:job.id,p_chat:cid})!==true)throw Error("Approval changed");
    const result=await tg(token,photo?"sendPhoto":"sendMessage",{chat_id:cid,allow_paid_broadcast:false,...(photo?{photo,caption:body}:{text:body})});
    if(!Number.isSafeInteger(result.message_id)||result.message_id<=0)throw Error("Invalid send result");
    mid=result.message_id;
   }catch{
    await rpc("sam_marketing_finish",{p_id:job.id,p_sent:false,p_message:null});
    return response(200,"needs_review");
   }
   // A failed final write leaves the attempt blocked; never resend.
   await rpc("sam_marketing_finish",{p_id:job.id,p_sent:true,p_message:mid});
  }
  return response(200,"batch_complete");
 }catch{return response(503,"worker_stopped")}
});
