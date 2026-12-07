import sys
from PIL import Image
d,out,*names=sys.argv[1:]
h=1000
ims=[Image.open(f"{d}/{n}.png").convert("RGB") for n in names]
ims=[i.resize((int(i.width*h/i.height),h)) for i in ims]
W=sum(i.width for i in ims)+10*(len(ims)-1)
s=Image.new("RGB",(W,h),"#888"); x=0
for i in ims: s.paste(i,(x,0)); x+=i.width+10
s.save(out)
