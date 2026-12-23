import re,sys,os,hashlib,colorsys
from PIL import Image,ImageDraw,ImageFont
fp='/usr/share/fonts/truetype/dejavu/DejaVuSansCondensed.ttf'; S=2; art={}
def pic(p):
    if p not in art:
        n=re.search(r'Art[\\\\](\w+)',p)
        if n: art[p]=Image.open('../src/Art/'+n[1]+'.tga').convert('RGBA')
        else:
            h=int(hashlib.md5(p.encode()).hexdigest()[:4],16)/65535; im=Image.new('RGBA',(64,64)); 
            for y in range(64):
                c=colorsys.hsv_to_rgb(h,.45,.30+.45*(1-y/64)); im.paste(tuple(int(v*255) for v in c)+(255,),(0,y,64,y+1))
            art[p]=im
    return art[p]
def parts(t,c):
    out=[];cur=c
    for m in re.finditer(r'\|c(..)(......)|\|r|([^|]+)',t):
        if m[2]: cur=tuple(int(m[2][i:i+2],16) for i in(0,2,4))
        elif m[0]=='|r': cur=c
        else: out.append((m[3],cur))
    return out
def draw(n,W,H):
    im=Image.new('RGB',(W*S,H*S),(58,66,60))
    for l in open(f'/tmp/shots/{n}.txt'):
        k,x,y,w,h,r,g,b,a,fs,j,wrap,tex,tc,t=l.rstrip('\n').split('\t'); x,y,w,h,r,g,b,a=map(float,(x,y,w,h,r,g,b,a)); Y=H-y-h
        if k=='tex':
            if w<=0 or h<=0: continue
            sz=(max(1,round((x+w)*S)-round(x*S)),max(1,round((Y+h)*S)-round(Y*S)))
            if tex:
                p=pic(tex); u=list(map(float,tc.split(','))); p=p.crop((round(u[0]*p.width),round(u[2]*p.height),round(u[1]*p.width),round(u[3]*p.height))).resize(sz,Image.LANCZOS)
                R,G,B,A=p.split(); f=lambda c,v:c.point(lambda q:int(min(255,q*v))); m=f(A,a); ov=Image.merge('RGB',(f(R,r),f(G,g),f(B,b)))
            else: ov=Image.new('RGB',sz,(int(r*255),int(g*255),int(b*255))); m=Image.new('L',sz,int(min(1,a)*255))
            im.paste(ov,(round(x*S),round(Y*S)),m)
        elif t:
            f=ImageFont.truetype(fp,int(fs)*S); d=ImageDraw.Draw(im); P=parts(t,(int(r*255),int(g*255),int(b*255)))
            lines=[[]];cx=0
            for s,c in P:
              for pi,piece in enumerate(s.split('\x01')):
                if pi: lines.append([]);cx=0
                for wd in re.findall(r'\S+\s*|\s+',piece):
                    tw=f.getlength(wd)
                    if wrap=='1' and w and cx+tw>w*S and cx: lines.append([]);cx=0
                    lines[-1].append((wd,c));cx+=tw
            lh=(int(fs)+3)*S; ty=Y*S+((h*S-lh*len(lines))/2 if h>0 else 0)
            for L in lines:
                tot=sum(f.getlength(s) for s,_ in L); over=w and tot>w*S+1
                px=x*S+(0 if j=='LEFT' or over or not w else (w*S-tot if j=='RIGHT' else (w*S-tot)/2))
                if over and wrap!='1': print(n,'too long:',''.join(s for s,_ in L),round(tot/S),'>',round(w))
                stop=(x+w)*S if over else 1e9
                for s,c in L:
                    for ch in s:
                        if px+f.getlength(ch)>stop: break
                        d.text((px,ty),ch,font=f,fill=tuple(int(v*a+20*(1-a)) for v in c)); px+=f.getlength(ch)
                ty+=lh
    im.save(f'/tmp/shots/{n}.png'); return im
W,H=int(sys.argv[1]),int(sys.argv[2])
for n in sys.argv[3:]: draw(n,W,H)
