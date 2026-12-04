const { chromium } = require('playwright');
const fs=require('fs'); const mark=require('./mark.js');
const OUT=require('path').join(__dirname,'..')+'/';
const font=`font-family:'Inter Display','Inter',sans-serif;`;
const wordmark=(size)=>`<span style="${font}font-weight:800;font-size:${size}px;letter-spacing:-0.02em;color:#EEF2F3">Call<span style="color:#3DDCC4">Map</span></span>`;
const jobs=[
 ['callmap-logo-400.png',400,400,`<div style="width:400px;height:400px">${mark().replace('width="512" height="512"','width="400" height="400"')}</div>`],
 ['callmap-logo-1024.png',1024,1024,`<div>${mark().replace('width="512" height="512"','width="1024" height="1024"')}</div>`],
 ['callmap-icon-64-preview.png',64,64,`<div>${mark({small:true}).replace('width="512" height="512"','width="64" height="64"')}</div>`],
 ['callmap-icon-256-small-variant.png',256,256,`<div>${mark({small:true}).replace('width="512" height="512"','width="256" height="256"')}</div>`],
 ['callmap-banner-1600x400.png',1600,400,`<div style="width:1600px;height:400px;position:relative;overflow:hidden;background:linear-gradient(135deg,#173A40,#0C1C21 70%)">
   <svg width="1600" height="400" style="position:absolute;inset:0" fill="none" stroke="#2A6B70" stroke-width="3" stroke-linecap="round" opacity=".55">
    <path d="M-20 300 C200 250 380 320 620 270 S 1000 180 1250 230 S 1500 300 1640 250"/>
    <path d="M-20 350 C220 300 420 370 660 320 S 1050 230 1290 280 S 1520 350 1640 300" opacity=".7"/>
    <path d="M700 -10 C760 60 900 80 1000 60 S 1250 10 1350 60 S 1550 120 1640 90" opacity=".6"/>
    <path d="M760 -10 C820 40 940 50 1040 30 S 1280 -10 1380 30" opacity=".4"/>
   </svg>
   <div style="position:absolute;left:110px;top:70px">${mark().replace('width="512" height="512"','width="260" height="260"')}</div>
   <div style="position:absolute;left:420px;top:92px">${wordmark(150)}</div>
   <div style="position:absolute;left:428px;top:268px;${font}font-weight:600;font-size:30px;letter-spacing:.18em;text-transform:uppercase;color:#9BB3B6">Battleground map <span style="color:#FFB627">Â·</span> Quick calls</div>
  </div>`],
 ['callmap-wordmark-dark.png',1200,300,`<div style="width:1200px;height:300px;background:#0C1C21;display:flex;align-items:center;gap:40px;padding-left:60px;box-sizing:border-box">${mark().replace('width="512" height="512"','width="190" height="190"')}${wordmark(140)}</div>`],
 ['callmap-wordmark-transparent.png',1200,300,`<div style="width:1200px;height:300px;display:flex;align-items:center;gap:40px;padding-left:60px;box-sizing:border-box">${mark().replace('width="512" height="512"','width="190" height="190"')}${wordmark(140)}</div>`],
];
(async()=>{const b=await chromium.launch();
 for(const [f,w,h,html] of jobs){const p=await b.newPage({viewport:{width:w,height:h},deviceScaleFactor:1});
  await p.setContent(`<html><body style="margin:0;background:transparent">${html}</body></html>`);await p.evaluate(()=>document.fonts.ready);
  await p.screenshot({path:OUT+f,omitBackground:true,clip:{x:0,y:0,width:w,height:h}});await p.close();}
 fs.writeFileSync(OUT+'callmap-mark.svg',mark());fs.writeFileSync(OUT+'callmap-icon-small.svg',mark({small:true}));
 await b.close();})();
