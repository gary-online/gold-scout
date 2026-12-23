const {Resvg}=require('@resvg/resvg-js'),fs=require('fs');
const names=['home','gavel','hammer','pick','pig-money','settings','help','refresh','x','scan','scale','coins','search','bell','plus','minus','chevron-up','arrows-diagonal-minimize-2'];
fs.mkdirSync('png',{recursive:true});
for(const n of names){let p='node_modules/@tabler/icons/icons/outline/'+n+'.svg'; if(!fs.existsSync(p)){console.log('missing',n);continue}
 let s=fs.readFileSync(p,'utf8').replace(/currentColor/g,'#ffffff').replace('stroke-width="2"','stroke-width="1.9"');
 fs.writeFileSync('png/'+n+'.png',new Resvg(s,{fitTo:{mode:'width',value:n=='scale'?256:56}}).render().asPng());}
