// Draft-only secretary. Incoming text is treated as data, not instructions.
export function classifyDraft(text){
 const s=String(text||'').slice(0,4000).toLowerCase();
 const en=/[a-z]{3}/i.test(s)&&!/[а-яё]/i.test(s);
 if(/парол|токен|код подтверждения|otp|password|verification code|bank card|номер карты|паспорт/.test(s))return {category:'sensitive',draft:null};
 if(/цена|стоимост|сколько стоит|бюджет|price|cost|budget|quote/.test(s))return {category:'pricing',draft:en?'Thanks for your interest! Could you share the scope, desired outcome and timeline? I can prepare a proposal after reviewing the requirements.':'Спасибо за интерес! Расскажите, пожалуйста, о задаче, желаемом результате и сроках. После уточнения требований смогу подготовить предложение.'};
 if(/сайт|бот|crm|приложени|автоматизац|website|telegram bot|automation|mini app/.test(s))return {category:'development',draft:en?'Thanks for reaching out! What business process would you like to improve, and what is already in place? I can suggest a suitable solution.':'Спасибо за обращение! Какой бизнес-процесс вы хотите улучшить и какие инструменты уже используете? После этого предложу подходящее решение.'};
 if(/встреч|созвон|звонок|meeting|call|schedule/.test(s))return {category:'meeting',draft:en?'Happy to discuss. Could you suggest two convenient time slots and your time zone? I will confirm availability.':'Готов обсудить. Предложите, пожалуйста, два удобных времени и ваш часовой пояс — уточню доступность.'};
 return {category:'manual',draft:null};
}
export function eligible(msg,connection,owner,allowed,now=Math.floor(Date.now()/1000)){
 return !!(msg&&connection?.is_enabled===true&&String(connection.user?.id)===owner&&msg.chat?.type==='private'&&allowed.has(String(msg.chat.id))&&msg.from&&!msg.from.is_bot&&String(msg.from.id)!==owner&&String(msg.from.id)===String(msg.chat.id)&&!msg.sender_business_bot&&typeof msg.text==='string'&&msg.text.trim()&&Number.isFinite(msg.date)&&msg.date<=now+60&&now-msg.date<=86400);
}
