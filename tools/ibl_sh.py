import bpy, numpy as np, sys, json
a=sys.argv[sys.argv.index('--')+1:]
img=bpy.data.images.load(a[0]); w,h=img.size
px=np.array(img.pixels[:],dtype=np.float32).reshape(h,w,4)[::-1,:,:3]  # üst satır ilk
v=(np.arange(h)+0.5)/h; u=(np.arange(w)+0.5)/w
th=v*np.pi; ph=(u-0.5)*2*np.pi
T,P=np.meshgrid(th,ph,indexing='ij')
y=np.cos(T); s=np.sin(T); x=s*np.sin(P); z=-s*np.cos(P)
dw=(np.pi/h)*(2*np.pi/w)*s
polys=[np.ones_like(x),y,z,x,x*y,y*z,3*z*z-1,x*z,x*x-y*y]
c=[0.282095,0.488603,0.488603,0.488603,1.092548,1.092548,0.315392,1.092548,0.546274]
A=[np.pi]+[2*np.pi/3]*3+[np.pi/4]*5
out=[]
for i in range(9):
    L=(px*(c[i]*polys[i]*dw)[...,None]).sum((0,1))
    out.append((L*A[i]/np.pi*c[i]).tolist())
json.dump(out,open(a[1],'w')); print('SH',out[0])
