'use strict';
/* Themes៖ ជ្រើស palette និងស្តាយ ហើយគណនាពណ៌ទាំងអស់ដោយស្វ័យប្រវត្តិ ដើម្បីឱ្យអក្សរអានបានជានិច្ច */
const PAL={silver:['ខ្មៅ ប្រាក់','#2459d6','#0a0c0f'],gold:['ខ្មៅ មាស','#8f6510','#15110a'],navy:['ទឹកប៊ិច','#2456c9','#0f1f45'],sky:['ផ្ទៃមេឃ','#0273b5','#0c2536'],ocean:['សមុទ្រ','#0b7285','#06272f'],emerald:['មរកត','#0f7a55','#07281f'],
  orange:['ទឹកក្រូច','#c2500c','#26140a'],ruby:['ត្បូងទទឹម','#b51f3c','#2c0a12'],pink:['ផ្កាឈូក','#c02672','#2b0c1f'],violet:['ស្វាយ','#6b3fd0','#1e1238'],coffee:['កាហ្វេ','#7b4b2a','#231811'],mono:['ស ខ្មៅ','#16191f','#16191f'],blackcyan:['ខ្មៅ ខៀវភ្លឺ','#0b7a8f','#000000'],navygold:['ទឹកប៊ិច មាស','#8a6414','#0a1f44'],greengold:['បៃតង មាស','#8a6414','#063a2d']};
const TOPT={mode:['ពន្លឺ',{light:'ភ្លឺ',dark:'ងងឹត',auto:'តាមឧបករណ៍'}],side:['ម៉ឺនុយ',{dark:'ងងឹត',light:'ភ្លឺ',accent:'តាមពណ៌'}],kpi:['កាតលេខ',{line:'បន្ទាត់',soft:'ពណ៌ស្រាល',solid:'ពណ៌ពេញ',plain:'សាមញ្ញ'}],bg:['ផ្ទៃខាងក្រោយ',{grey:'ប្រផេះ',white:'ស',tint:'ពណ៌ស្រាល'}],r:['ជ្រុង',{sq:'ការ៉េ',md:'មធ្យម',rd:'មូល'}],size:['ទំហំអក្សរ',{s:'តូច',m:'ធម្មតា',l:'ធំ'}]};
const TDEF={p:'silver',mode:'light',side:'dark',kpi:'line',bg:'grey',r:'md',size:'m'};
const hexOk=h=>/^#[0-9a-f]{6}$/i.test(h||''),rgb=h=>[1,3,5].map(i=>parseInt(h.slice(i,i+2),16)),hex=a=>'#'+a.map(x=>Math.round(Math.max(0,Math.min(255,x))).toString(16).padStart(2,'0')).join('');
const mix=(a,b,t)=>{const x=rgb(a),y=rgb(b);return hex(x.map((v,i)=>v+(y[i]-v)*t))},lum=h=>{const[r,g,b]=rgb(h).map(v=>{v/=255;return v<=.03928?v/12.92:((v+.055)/1.055)**2.4});return .2126*r+.7152*g+.0722*b},con=(a,b)=>{const x=lum(a),y=lum(b);return(Math.max(x,y)+.05)/(Math.min(x,y)+.05)};
const until=(h,to,ref,n)=>{for(let i=0;i<24&&con(h,ref)<n;i++)h=mix(h,to,.08);return h};
/* ទទួលយកតែតម្លៃដែលស្គាល់ */
function cleanT(t){const o={...TDEF};if(t&&typeof t==='object'){if(PAL[t.p]||t.p==='custom')o.p=t.p;for(const k in TOPT)if(TOPT[k][1][t[k]])o[k]=t[k];if(o.p==='custom'){o.a=hexOk(t.a)?t.a.toLowerCase():'#2459d6';o.b=hexOk(t.b)?t.b.toLowerCase():'#0a0c0f'}}return o}
const isDark=t=>t.mode==='dark'||(t.mode==='auto'&&matchMedia('(prefers-color-scheme:dark)').matches);
function colors(t){const P=t.p==='custom'?[,t.a,t.b]:PAL[t.p],W='#ffffff',K='#000000',D=isDark(t),b0=until(P[2],K,W,9),accs=until(P[1],K,W,4.6);
  if(!D){const acc=accs;return{brand:b0,accs,acc,accd:mix(acc,K,.2),acc2:mix(acc,W,.89),acc3:mix(acc,W,.6),acct:until(mix(acc,K,.12),K,mix(acc,W,.89),4.6),on:W,bg:t.bg==='white'?W:t.bg==='tint'?mix(acc,W,.94):'#eef0f3',card:W,soft:'#f1f3f6',soft2:'#e4e7ec',hair:'#e2e5ea',line:'#e6e8ec',bd:'#cdd1d8',ink:'#0a0c0f',tx2:'#3b4351',muted:'#5b6472',bl:mix(b0,W,.16),bl2:mix(b0,W,.32),
    good:'#13702f','good-bg':'#dcf5e4',bad:'#b91c1c','bad-bg':'#fde4e4',warn:'#7a5200','warn-bg':'#fff1c9',info:'#1d4fbf','info-bg':'#dfeaff',wait:'#99330a','wait-bg':'#ffe6d6'}}
  const bg=mix('#0f1216',accs,t.bg==='tint'?.12:t.bg==='white'?0:.05),card=mix(bg,W,.055),acc=until(P[1],W,card,5),br=until(mix(accs,K,.6),K,W,9);
  return{brand:br,accs,acc,accd:mix(acc,W,.2),acc2:mix(card,acc,.18),acc3:mix(card,acc,.45),acct:until(acc,W,mix(card,acc,.18),4.6),on:con(acc,K)>con(acc,W)?'#0a0c0f':W,bg,card,soft:mix(card,W,.06),soft2:mix(card,W,.13),hair:mix(card,W,.12),line:mix(card,W,.12),bd:mix(card,W,.27),ink:'#f1f3f6',tx2:'#cfd5de',muted:'#a6aebb',bl:mix(br,W,.18),bl2:mix(br,W,.34),
    good:'#6fdc9a','good-bg':'#12351f',bad:'#ff9a9a','bad-bg':'#471a1c',warn:'#f5c95c','warn-bg':'#3d2f0b',info:'#9dbdff','info-bg':'#1b2c52',wait:'#ffb08a','wait-bg':'#45220f'}}
let TH=cleanT(),OWN=false,SHOPT=null,CUR={};
function applyT(t){TH=cleanT(t);CUR=colors(TH);const B=document.body,D=isDark(TH);for(const k in CUR)B.style.setProperty('--'+k,CUR[k]);
  B.style.setProperty('--r',{sq:'.15',md:'1',rd:'1.5'}[TH.r]);B.style.setProperty('--z',{s:'.92',m:'1',l:'1.1'}[TH.size]);B.style.setProperty('--side',D?mix(CUR.brand,'#000000',.25):CUR.brand);B.style.setProperty('--inv',colors({...cleanT(SHOPT||(OWN?TDEF:TH)),mode:'light'}).brand);
  B.dataset.mode=D?'dark':'light';B.dataset.side=TH.side;B.dataset.pal=TH.p;B.dataset.kpi=TH.kpi;const m=document.querySelector('meta[name=theme-color]');if(m)m.content=CUR.brand;const l=document.querySelector('#look');if(l)l.value=TH.p}
function saveT(){try{OWN?localStorage.setItem('ads-theme',JSON.stringify(TH)):localStorage.removeItem('ads-theme')}catch(e){}}
function setT(c){OWN=true;applyT({...TH,...c});saveT()}
/* Theme ហាង ប្រើលើគ្រប់ឧបករណ៍ លុះត្រាតែអ្នកប្រើជ្រើសផ្ទាល់ខ្លួន */
function shopT(t){SHOPT=t&&t.p?t:null;try{SHOPT?localStorage.setItem('ads-shop-theme',JSON.stringify(SHOPT)):localStorage.removeItem('ads-shop-theme')}catch(e){}applyT(OWN?TH:SHOPT||TDEF)}
try{SHOPT=JSON.parse(localStorage.getItem('ads-shop-theme'));const o=localStorage.getItem('ads-theme'),old=localStorage.getItem('ads-look');OWN=!!o;applyT(o?JSON.parse(o):old==='color'?{side:'light',kpi:'solid'}:old==='clean'?{p:'mono',side:'light',kpi:'plain',bg:'white'}:SHOPT)}catch(e){applyT()}
matchMedia('(prefers-color-scheme:dark)').addEventListener?.('change',()=>TH.mode==='auto'&&applyT(TH));
