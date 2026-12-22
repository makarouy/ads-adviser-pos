'use strict';
/* ជ្រើសរវាងប្រព័ន្ធពិត និងទិន្នន័យគំរូ រួចបើកកម្មវិធី */
{
let conn=null,sample=false;
try{conn=JSON.parse(localStorage.getItem('ads-conn'));sample=localStorage.getItem('ads-sample')==='1'}catch(e){}
const C=window.CONFIG=window.CONFIG||{};
if(C.SUPABASE_URL)sample=false;
else if(conn&&conn.u&&conn.k){C.SUPABASE_URL=conn.u;C.SUPABASE_KEY=conn.k;window.LOCAL_CONN=true}
if(location.protocol==='app:')window.DESKTOP=true;
window.SAMPLE=sample;
for(const f of['theme.js',sample?'demo.js':'vendor/supabase.js','lang.js','app.js','extra.js']){const s=document.createElement('script');s.src=f;s.async=false;document.body.append(s)}
}
