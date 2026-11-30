"""One-shot cloud queue worker. No private messages, paid broadcasts or retries."""
import json, os, re, sys
from urllib.request import Request, build_opener
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from bot import call,NoRedirect

def rpc_client(url,key):
    if not re.fullmatch(r"https://[a-z0-9]+[.]supabase[.]co",url) or not key:
        raise ValueError("Configure the approved Supabase project URL and private service key")
    def rpc(name,params):
        req=Request(url+"/rest/v1/rpc/"+name,data=json.dumps(params).encode(),headers={"apikey":key,"Authorization":"Bearer "+key,"Content-Type":"application/json"})
        try:
            with build_opener(NoRedirect()).open(req,timeout=15) as r:
                raw=r.read(65536)
                return json.loads(raw) if raw else None
        except Exception:
            raise RuntimeError("Database operation failed: "+name) from None
    return rpc

def run_once(rpc,telegram,token):
    job=rpc("sam_marketing_claim",{})
    if job is None:return {"status":"idle"}
    jid=job.get("id")
    if not isinstance(jid,str) or not re.fullmatch(r"[0-9a-f-]{36}",jid):raise RuntimeError("Invalid claim identity")
    try:
        chat_id=job.get("chat_id","")
        if not isinstance(chat_id,str) or not re.fullmatch(r"-[1-9]\d{0,15}",chat_id):raise ValueError()
        chat_id=int(chat_id)
        body=job.get("body")
        photo=job.get("photo_file_id")
        if not isinstance(body,str) or not 1<=len(body)<=(1024 if photo else 4096):raise ValueError()
        if photo and (not isinstance(photo,str) or not re.fullmatch(r"[A-Za-z0-9_-]{1,500}",photo)):raise ValueError()
        me=telegram(token,"getMe",{})
        if not me.get("is_bot") or me.get("username","").lower()!="samobrankalankabot":raise ValueError()
        chat=telegram(token,"getChat",{"chat_id":chat_id})
        if chat.get("id")!=chat_id or chat.get("type") not in ("group","supergroup","channel"):raise ValueError()
        member=telegram(token,"getChatMember",{"chat_id":chat_id,"user_id":me["id"]})
        status=member.get("status")
        if chat["type"]=="channel":
            if status!="creator" and not (status=="administrator" and member.get("can_post_messages") is True):raise ValueError()
        elif status not in ("creator","administrator","member"):raise ValueError()
        elif status=="member":
            perms=chat.get("permissions",{})
            if not perms.get("can_send_messages") or photo and not perms.get("can_send_photos"):raise ValueError()
        payload={"chat_id":chat_id,"allow_paid_broadcast":False}
        payload.update({"photo":photo,"caption":body} if photo else {"text":body})
        result=telegram(token,"sendPhoto" if photo else "sendMessage",payload)
        message_id=result.get("message_id")
        if type(message_id) is not int or message_id<=0:raise ValueError()
    except Exception:
        rpc("sam_marketing_finish",{"p_id":jid,"p_sent":False,"p_message":None})
        return {"status":"needs_review"}
    # If this final write fails, leave the claim attempted, never resend.
    rpc("sam_marketing_finish",{"p_id":jid,"p_sent":True,"p_message":message_id})
    return {"status":"sent"}

def main():
    if os.environ.get("SAM_CLOUD_WORKER_ENABLED")!="1":
        print('{"status":"disabled"}');return
    token=os.environ.get("TELEGRAM_BOT_TOKEN","")
    if not re.fullmatch(r"\d+:[A-Za-z0-9_-]+",token):raise SystemExit("Bot token missing")
    rpc=rpc_client(os.environ.get("SAM_SUPABASE_URL",""),os.environ.get("SAM_SUPABASE_SERVICE_KEY",""))
    try: print(json.dumps(run_once(rpc,call,token)))
    except Exception: raise SystemExit("Worker stopped; review pending attempts before continuing") from None
if __name__=="__main__":main()
