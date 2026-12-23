import math,random
from PIL import Image,ImageDraw,ImageFilter,ImageChops
import numpy as np
# Usage: cd tools/art && npm install && node icons.js && python3 art.py  (needs Pillow and numpy)
OUT='../../src/Art/'
import os; os.makedirs(OUT,exist_ok=True)
random.seed(7); np.random.seed(7)
def save(im,n): im.convert('RGBA').save(OUT+n+'.tga')
# rounded fill and rounded line, cut into nine pieces by the addon
S=8
def rr(line):
    im=Image.new('L',(64*S,64*S),0); d=ImageDraw.Draw(im); r=16*S
    d.rounded_rectangle((0,0,64*S-1,64*S-1),r,fill=255)
    if line: d.rounded_rectangle((2*S,2*S,62*S-1,62*S-1),14*S,fill=0)
    a=im.resize((64,64),Image.LANCZOS); o=Image.new('RGBA',(64,64),(255,255,255,0)); o.putalpha(a); return o
save(rr(False),'round'); save(rr(True),'line')
# icon sheet: 8 x 4 cells of 64
names=['home','gavel','hammer','pick','pig-money','settings','help','refresh','x','scan','search','bell','plus','minus','coins']
sheet=Image.new('RGBA',(512,256),(255,255,255,0))
for i,n in enumerate(names):
    ic=Image.open('png/'+n+'.png').convert('RGBA'); w=Image.new('RGBA',ic.size,(255,255,255,0)); w.putalpha(ic.getchannel('A'))
    sheet.paste(w,((i%8)*64+4,(i//8)*64+4))
# last row: soft glow and a corner grip
g=Image.new('L',(64,64),0)
for y in range(64):
    for x in range(64): g.putpixel((x,y),int(255*max(0,1-math.hypot(x-31.5,y-31.5)/31)**2))
w=Image.new('RGBA',(64,64),(255,255,255,0)); w.putalpha(g); sheet.paste(w,(0,192))
gr=Image.new('L',(256,256),0); d=ImageDraw.Draw(gr)
for k in (60,130,200): d.line((k,235,235,k),fill=255,width=16)
w=Image.new('RGBA',(64,64),(255,255,255,0)); w.putalpha(gr.resize((64,64),Image.LANCZOS)); sheet.paste(w,(64,192))
save(sheet,'icons')
# ---- header: a vault of gold
W,H,K=2048,128,3; w,h=W*K,H*K
X,Y=np.meshgrid(np.linspace(0,1,w),np.linspace(0,1,h))
base=np.zeros((h,w,3))
base+=np.array([15,12,10])
glow=np.exp(-(((X-.86)/.16)**2+((Y-.75)/.7)**2)); glow2=np.exp(-(((X-.68)/.10)**2+((Y-.95)/.6)**2))
base+=glow[...,None]*np.array([120,72,22])+glow2[...,None]*np.array([70,42,14])
im=Image.fromarray(np.clip(base,0,255).astype('uint8')); d=ImageDraw.Draw(im,'RGBA')
# stone arches with lit edges
for cx in np.arange(.50,1.02,.085):
    c=int(cx*w); aw=int(.034*w); top=int(.10*h)
    lit=max(0,1-abs(cx-.86)/.4)
    d.rounded_rectangle((c-aw,top,c+aw,h+200),aw,fill=(8,6,8,150))
    d.arc((c-aw,top,c+aw,top+2*aw),180,360,fill=(int(150*lit+30),int(98*lit+22),int(38*lit+14),210),width=K*2)
    for s in(-1,1): d.line((c+s*aw,top+aw,c+s*aw,h),fill=(int(130*lit+24),int(84*lit+18),int(32*lit+12),190),width=K*2)
# hanging lanterns
for cx in(.585,.755,.925):
    c=int(cx*w); y=int(.30*h); d.line((c,0,c,y),fill=(60,44,24,255),width=K)
    halo=Image.new('RGBA',im.size,(0,0,0,0)); hd=ImageDraw.Draw(halo); hd.ellipse((c-90,y-60,c+90,y+120),fill=(255,176,70,120)); halo=halo.crop((c-260,0,c+260,h)).filter(ImageFilter.GaussianBlur(34)); im.paste(halo,(c-260,0),halo); d=ImageDraw.Draw(im,'RGBA')
    d.rounded_rectangle((c-11,y,c+11,y+34),5,fill=(255,214,120,255),outline=(70,46,18,255),width=4); d.polygon([(c-16,y),(c+16,y),(c,y-14)],fill=(60,42,20,255))
# coin piles
def height(x):
    p=0
    for c,s,a in((.62,.05,.34),(.71,.045,.50),(.80,.05,.62),(.875,.045,.86),(.955,.05,.66),(1.02,.05,.5)): p=max(p,a*math.exp(-((x-c)/s)**2))
    return p+.04
coins=[]
for _ in range(9500):
    x=random.uniform(.47,1.01); t=height(x)*min(1,max(0,(x-.47)/.10)); y=random.uniform(0,1)**.8*t
    coins.append((y,x))
coins.sort(reverse=True)
for y,x in coins:
    r=random.uniform(9,13)*K*.62; sq=random.uniform(.30,.62); cx=x*w; cy=h-(y*h)+random.uniform(-3,3)+4*K
    depth=.42+.58*(1-y/ (height(x)+.01)); light=max(.30,1-abs(x-.87)*2.1)*(.62+.38*random.random())*(.72+.4*(1-depth))
    rot=random.uniform(-.5,.5)
    n=18; pts=[(cx+r*math.cos(a)*math.cos(rot)-r*sq*math.sin(a)*math.sin(rot),cy+r*math.cos(a)*math.sin(rot)+r*sq*math.sin(a)*math.cos(rot)) for a in [2*math.pi*i/n for i in range(n)]]
    c=lambda a,b,e:(int(min(255,a*light)),int(min(255,b*light)),int(min(255,e*light)),255)
    d.polygon([(px,py+K*1.8) for px,py in pts],fill=c(92,54,14)); d.polygon(pts,fill=c(226,160,48))
    inn=[(cx+(px-cx)*.72,cy+(py-cy)*.72) for px,py in pts]; d.polygon(inn,fill=c(248,198,86)); d.line(pts[9:17],fill=c(300,250,170),width=K)
# gems and sparkles
for _ in range(26):
    x=random.uniform(.60,.99); y=h-random.uniform(.1,.85)*height(x)*h; s=random.uniform(3.5,6)*K; col=random.choice([(214,60,66),(70,140,230),(80,190,110),(170,90,220)])
    d.polygon([(x*w,y-s),(x*w+s,y),(x*w,y+s*1.1),(x*w-s,y)],fill=col+(255,)); d.polygon([(x*w,y-s),(x*w+s*.5,y-s*.1),(x*w,y+s*.2),(x*w-s*.5,y-s*.1)],fill=tuple(min(255,v+75) for v in col)+(255,))
sp=Image.new('RGBA',im.size,(0,0,0,0)); sd=ImageDraw.Draw(sp)
for _ in range(34):
    x=random.uniform(.60,.99); y=h-random.uniform(.25,1.02)*height(x)*h; s=random.uniform(5,12)*K*.8
    sd.line((x*w-s,y,x*w+s,y),fill=(255,244,200,230),width=K); sd.line((x*w,y-s,x*w,y+s),fill=(255,244,200,230),width=K); sd.ellipse((x*w-K*1.6,y-K*1.6,x*w+K*1.6,y+K*1.6),fill=(255,255,235,255))
im=im.convert('RGBA'); im.alpha_composite(sp.filter(ImageFilter.GaussianBlur(5))); im.alpha_composite(sp)
a=np.asarray(im.convert('RGB')).astype(float)
fade=np.clip((X-.44)/.22,0,1)[...,None]**1.4; a=a*fade+np.array([15,12,10])*(1-fade)
a*=(1-.55*np.clip((Y-.80)/.2,0,1)**1.5)[...,None]
im=Image.fromarray(np.clip(a,0,255).astype('uint8')).resize((W,H),Image.LANCZOS); save(im,'banner')
# ---- logo: a gold coin with scales
n=1024; L=Image.new('RGBA',(n,n),(0,0,0,0)); d=ImageDraw.Draw(L); c=n/2
def ring(r0,r1,f):
    yy,xx=np.mgrid[0:n,0:n]; R=np.hypot(xx-c,yy-c); A=np.arctan2(yy-c,xx-c); m=(R<=r1)&(R>=r0); t=f(A,R)
    arr=np.zeros((n,n,4),'uint8'); arr[...,0]=np.clip(255*t,0,255); arr[...,1]=np.clip(196*t,0,255); arr[...,2]=np.clip(92*t,0,255); arr[...,3]=m*255; return Image.fromarray(arr)
L.alpha_composite(ring(0,500,lambda A,R:.20+0*A)); L.alpha_composite(ring(420,490,lambda A,R:.62+.40*np.cos(A+2.3))); L.alpha_composite(ring(0,412,lambda A,R:.17+.10*np.cos(A-.8)*(R/412)+.05)); L.alpha_composite(ring(388,402,lambda A,R:.55-.35*np.cos(A+2.3)))
for i in range(48):
    a=2*math.pi*i/48; d.line((c+430*math.cos(a),c+430*math.sin(a),c+480*math.cos(a),c+480*math.sin(a)),fill=(70,44,14,120),width=7)
ic=Image.open('png/scale.png').convert('RGBA').resize((560,560),Image.LANCZOS); m=ic.getchannel('A')
for off,col in((10,(30,18,6,255)),(0,(255,214,112,255))):
    t=Image.new('RGBA',ic.size,col); t.putalpha(m); L.alpha_composite(t,(int(c-280),int(c-292+off)))
save(L.resize((128,128),Image.LANCZOS),'logo')
