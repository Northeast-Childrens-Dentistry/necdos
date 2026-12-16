const field=document.querySelector('input'),nav=document.querySelector('nav')
function update(){
 const raw=field.value.trim().toLowerCase()
 const match=raw.match(/^(?:https:\/\/)?([a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?)(?:\.carestack\.com)?\/?$/)
 const valid=match && (!raw.startsWith('https:') || /\.carestack\.com\/?$/.test(raw))
 document.querySelector('form button').disabled=!valid
 document.querySelector('output').textContent=!raw?'You can also paste your full CareStack address.':
   valid?'https://'+match[1]+'.carestack.com':'Check the practice name or paste the address without a path.'
}
field.oninput=update
field.onpaste=e=>{
 const val=e.clipboardData.getData('text').trim()
 if(/^(https:\/\/)?[a-z0-9-]+\.carestack\.com\/?$/i.test(val)){
   e.preventDefault();field.value=val.replace(/^https:\/\//i,'').split('.')[0];update()
 }
}
document.querySelector('form').onsubmit=e=>{e.preventDefault();desk.send('save',field.value)}
function button(label,title,action,num){
 const b=document.createElement('button')
 b.textContent=label;b.title=title;b.setAttribute('aria-label',title)
 b.onclick=()=>desk.send(action,num);return b
}
desk.listen(s=>{
 if(s.setup){
   const main=document.querySelector('main')
   if(!main.hidden)return
   main.hidden=false;field.value=s.id;update();field.select();return
 }
 nav.hidden=s.tabs.length<2&&!s.login;nav.replaceChildren()
 if(nav.hidden)return
 if(s.login){
   const fill=button('Fill login','Fill saved login','fill')
   fill.className='login-action primary'
   const manage=button('Manage login','Manage login','manage')
   manage.className='login-action'
   nav.append(fill,manage)
 }
 if(s.tabs.length<2)return
 for(const n of s.tabs){
   const g=document.createElement('div')
   g.className='group'+(n===s.active?' active':'')
   g.append(button('CareStack '+n,'Select tab '+n,'select',n),button('↗','Detach tab '+n,'detach',n),button('×','Close tab '+n,'close',n))
   nav.append(g)
 }
 nav.append(button('+','New tab','new'))
 nav.querySelector('.active')?.scrollIntoView({inline:'nearest'})
})
