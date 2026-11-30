// Operator-only menu setup. No message send, no webhook change, no secret output.
async function main(){
 if(process.env.SAM_CONFIGURE_MENU!=="1"){console.log("SAM_MENU: DRY_RUN");return}
 const url="https://samobranka-preview.vercel.app/";
 const token=process.env.TELEGRAM_BOT_TOKEN;
 if(!token)throw Error("Bot credential missing");
 const page=await fetch(url,{redirect:"error",signal:AbortSignal.timeout(12000)});
 const html=await page.text();
 if(!page.ok||!html.includes("telegram-web-app.js")||!html.includes("marketingView")||!html.includes("workspaceNavigation"))throw Error("Public Mini App not accessible");
 const registry=await fetch(new URL("./marketing/communities.json",url),{redirect:"error",signal:AbortSignal.timeout(12000)});
 if(!registry.ok||(await registry.json()).communities.length!==30)throw Error("Public registry unavailable");
 console.log("SAM_PUBLIC_MINIAPP: VERIFIED");
 async function api(method,params={}){
  try{
   const r=await fetch("https://api.telegram.org/bot"+token+"/"+method,{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify(params),redirect:"error",signal:AbortSignal.timeout(12000)});
   const j=await r.json();if(!r.ok||!j.ok)throw Error();return j.result;
  }catch{throw Error("Telegram operation failed: "+method)}
 }
 const me=await api("getMe");if(!me.is_bot||me.username?.toLowerCase()!=="samobrankalankabot")throw Error("Unexpected bot");
 await api("setChatMenuButton",{menu_button:{type:"web_app",text:"Самобранка",web_app:{url}}});
 const result=await api("getChatMenuButton");
 if(result.type!=="web_app"||result.web_app?.url!==url)throw Error("Menu verification failed");
 console.log("SAM_MENU: VERIFIED");
}
await main().catch(e=>{console.error("SAM_MENU: FAILED");process.exitCode=1});
