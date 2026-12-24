"""The head of the survivor for the bestiary, cut out along a line drawn by hand: this one has no sheet of loose parts."""
import numpy as np
from PIL import Image, ImageDraw
import make_enemies as m
# outline of the head in px of the 6x view (crop started at x=20)
P=[(395,0),(560,0),(575,130),(700,260),(700,380),(600,505),(585,420),(545,470),(528,540),(500,548),(440,520),(408,548),(350,515),(330,480),(290,508),(262,490),(210,492),(100,470),(30,420),(30,210),(100,120),(250,50),(400,50)]
f = m.figures(m.cut(m.SRC + "e_survivor_act.webp"), 8, 2)[0][0].copy()
k=8; M=Image.new('L',(f.shape[1]*k,f.shape[0]*k))
ImageDraw.Draw(M).polygon([((x/6+20)*k,y/6*k) for x,y in P],fill=255)
M=M.resize((f.shape[1],f.shape[0]),Image.LANCZOS)
f[...,3]=np.minimum(f[...,3],np.asarray(M))
ys,xs=np.nonzero(f[...,3]>8); f=f[ys.min():ys.max()+1,xs.min():xs.max()+1]
im=Image.fromarray(f); s=124/max(im.size); im=im.resize((round(im.width*s),round(im.height*s)),Image.LANCZOS)
m.head('survivor',np.array(im))
