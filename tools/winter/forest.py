"""Winter clearing. Original procedural fir boughs, KRB2 mesh and yard cut.
Run from tools/winter or use bake.py. No game, reference footage or external art needed.
"""
from io import BytesIO
from math import sin, cos, pi, sqrt
from random import Random
from pathlib import Path
import struct

def open_yard(file):
    # Remove the porch, mailbox (five boxes), cabin and fences.
    return bare_windows(cut_mesh(file, "bar_yard", 19826, 8338, [(312,11240)]))


def bare_windows(data):
    s = data.decode("ascii").splitlines()
    base = s.index(" Mesh bar_yard {")+2
    # The inner casing reaches z=-8.020. Recess each exterior jamb's
    # opening edge into the timber so the two sides never share a plane.
    for part,x,offset in ((0,-2.2,-.008),(1,-.7,.008),(5,.6,-.008),(6,2.4,.008)):
        for i in range(base+24*part,base+24*(part+1)):
            a = s[i].split(";")
            if abs(float(a[0])*1.22-x)<.00001:
                a[0] = f"  {(x+offset)/1.22:.7f}"
                s[i] = ";".join(a)
    # 23 Dec. Both outside sills lay exactly on the interior wall (z=-8).
    # Sink the front faces 6 mm behind the timber under the openings.
    for part in (3,8):
        for i in range(base+24*part,base+24*(part+1)):
            a = s[i].split(";")
            if abs(float(a[2])*1.22+8)<.00001:
                a[2] = f"{-8.006/1.22:.7f}"
                s[i] = ";".join(a)
    return ("\n".join(s)+"\n").encode("ascii")


def fit_boards(data):
    # 23 Dec. Inset the backs of the planks into the trim. Keep the top
    # brace proud of the two lower crossing boards. Preserve nail positions.
    s = data.decode("ascii").splitlines()
    base = s.index(" Mesh bar_stage_boards {")+2
    if s[base-1].strip() != "924;":
        raise ValueError("Check the boarded window layout")
    for part,shift in enumerate((-.0015,0,0,0,0,0,.001)):
        for i in range(base+132*part,base+132*(part+1)):
            a = s[i].split(";")
            z = float(a[2])*1.22
            if abs(z+7.96)<.00001: z -= .002
            if part == 6 and abs(z+7.925)<.00001: z -= .003
            a[2] = f"{(z+shift)/1.22:.7f}"
            s[i] = ";".join(a)
    return ("\n".join(s)+"\n").encode("ascii")


def cut_mesh(file, name, n, count, cuts):
    s = file.read_text(encoding="ascii").splitlines()
    start = s.index(f" Mesh {name} {{")+1
    faces = start+n+1
    normals = s.index("  MeshNormals {")+1
    tex = s.index("  MeshTextureCoords c1 {")+1
    mat = s.index("  MeshMaterialList {")+2
    if (s[start].strip() != f"{n};" or s[faces].strip() != f"{count};" or
            any(s[faces+i].strip() != s[normals+n+1+i].strip() for i in range(count+1))):
        raise ValueError(f"Unexpected mesh revision: {name}")
    keep = [i for i in range(n) if not any(lo<=i<hi for lo,hi in cuts)]
    remap = {i:j for j,i in enumerate(keep)}
    indices = []
    for line in s[faces+1:faces+1+count]:
        abc = [int(i) for i in line.strip(" ,;")[2:].split(",")]
        if any(i in remap for i in abc):
            indices.append("  3;"+",".join(str(remap[i]) for i in abc)+";,")
    for at,size,data in [(tex,n,[s[tex+1+i] for i in keep]),(mat,count,["   0,"]*len(indices)),
                         (normals+n+1,count,indices),(normals,n,[s[normals+1+i] for i in keep]),
                         (faces,count,indices),(start,n,[s[start+1+i] for i in keep])]:
        data[-1]=data[-1][:-1]+";"
        s[at:at+size+1]=[f"  {len(data)};"]+data
    return ("\n".join(s)+"\n").encode("ascii")


def atlas():
    # 8 variants of snow-loaded branch fans and a strip of bark.
    import numpy as np
    from PIL import Image
    rng=np.random.default_rng(746)
    N=384
    y,x=np.mgrid[0:N,0:N]/(N-1)
    x=2*x-1
    out=np.empty((3*N,3*N,4),dtype=np.uint8)
    def field(sx,sy):
        grid=rng.standard_normal((sy+1,sx+1))
        u,v=(x+1)*.49999*sx,y*.99999*sy
        i,j=u.astype(int),v.astype(int)
        a,b=u-i,v-j
        return (grid[j,i]*(1-a)+grid[j,i+1]*a)*(1-b)+(grid[j+1,i]*(1-a)+grid[j+1,i+1]*a)*b
    def sat(t):
        return np.clip(t,0.,1.)
    for tile in range(9):
        fine=field(140,106)
        patch=field(14,9)
        brush=field(46,17)
        if tile==8:
            value=1+.1*patch+.06*brush+.045*fine+.12*field(38,4)
            rgb=value[...,None]*np.array([81,68,66])
            alpha=np.ones_like(y)
        else:
            u=x+.06*np.sin(6*y+tile)*y+.014*brush+.007*fine
            w=np.abs(u)
            # Joined, tapering sprays. No individual needles at menu scale.
            mass=np.minimum(.81-.29*w-y,.4+1.42*y-w)
            light=.42+.35*y-.16*w
            for k in range(-5,6):
                f=k/5
                root=.15+.17*abs(f)
                tip=.94-.30*abs(f)**1.3+rng.uniform(-.06,.05)
                t=sat((y-root)/(tip-root))
                dist=np.abs(u-f*(.42+.47*t**.82))
                width=(.18+.05*sin(tile+k*4))*(1-t**3)+.008
                leaf=np.minimum(np.minimum(width-dist,tip-y),y-root+.075)
                mass=np.maximum(mass,leaf)
                light=np.where(leaf>0,np.maximum(light,.63+.24*t-.24*dist/width+.08*cos(k*8)),light)
            edge=.55+.079*np.cos(8*u+tile)+.027*np.sin(17*u-tile)-.20*w*w+.012*patch
            if tile in (2,5):edge-=.16
            if tile==6:edge+=.09
            cap=np.minimum(edge-y,.18+1.52*y-w)
            mass=np.maximum(mass,cap)
            alpha=sat((mass+.009*brush+.004*fine)*185+.5)
            shade=(light+.05*brush+.06*patch+.03*fine)*(1-.32*sat(1+cap*11))
            green=shade[...,None]*np.array([103,126,133])
            top=.65+.35*sat(y*2.7)-.16*w**2-.21*sat(1-cap*20)+.025*patch+.009*brush
            snow=top[...,None]*np.array([178,195,211])
            rgb=green+(snow-green)*sat(.55+cap*36)[...,None]
        # Clamp each tile independently before mip generation.
        pix=np.dstack((np.clip(rgb,0,255),alpha*255)).astype('uint8')
        row,col=divmod(tile,3)
        out[row*N:(row+1)*N,col*N:(col+1)*N]=np.pad(pix[8:-8,8:-8],((8,8),(8,8),(0,0)),mode='edge')
    buf=BytesIO()
    Image.fromarray(out).save(buf,format='PNG')
    return buf.getvalue()
def forest():
    rng=Random(4711)
    pick=rng.uniform
    vertices,indices=[],[]
    def point(x,y,z,n,tile,u,v,light,leaf=0):
        norm=sqrt(sum(i*i for i in n))
        vertices.append((x/1.22,y/1.22,z/1.22,*(i/norm for i in n),
                         (tile%3+.025+.95*u)/3,(tile//3+.025+.95*v)/3,*light,leaf))
    def grid(base,w,h):
        for j in range(h-1):
            for i in range(w-1):
                a=base+j*w+i
                indices.extend((a,a+1,a+w,a+w,a+1,a+w+1))

    def hill(x,d):
        return min(1,max(0,(d-28)/8))*(.6+.46*sin(x*.22+d*.28)+.26*cos(.45*x-.31*d))-.15
    # Roll the far edge of the existing snowfield into the distant stand.
    for d in range(28,57,2):
        for x in range(-48,49,2):
            h=hill(x,d)
            point(x,h,-d,(hill(x-.5,d)-hill(x+.5,d),1,hill(x,d+.5)-hill(x,d-.5)),
                  8,.15,.23,(1.,1.,1.),2)
    grid(0,49,15)

    def fir(x,d,h,r,tier_count,detail):
        y=hill(x,d)
        lean=pick(-.036,.036)*h
        stem=h*pick(.010,.019)
        sides=7 if detail else 4
        base=len(vertices)
        for t in (0,.4,.98):
            for i in range(sides+1):
                a=i*2*pi/sides
                radius=stem*(1.12-t)
                c=(.55 if t==0 else .86 if t==.4 else .29)
                point(x+t*lean+radius*cos(a),y+h*t,-d+radius*sin(a),
                      (cos(a),.04,sin(a)),8,i/sides,1-t,(c,c,c))
        grid(base,sides+1,3)
        angle=pick(0,2*pi)
        # Sweep branch fans on a loose spiral. Shorter lower sprays leave
        # trunk visible, and the last few fans close around a single leader.
        bare=pick(.218,.32) if h>5 else pick(.177,.237)
        count=tier_count*(6 if detail else 5)
        for k in range(count):
            t=k/(count-1)
            level=bare+(1-bare)*t
            angle+=pick(2.16,2.61)
            dx,dz=cos(angle),sin(angle)
            length=r*(.19+.81*(1-t**1.48))*pick(.72,1.14)
            drop=(length*.58+.063*h)*pick(.81,1.14)
            width=length*pick(.70,.96)
            bend=pick(-.19,.19)
            tile=rng.choice([2,5,0,1,7] if t<.4 else [0,1,3,4,6,7])
            if k>=count-4:
                level=1
                tile=6
            c=pick(.77,1.03)*(.63+.36*t)
            rows=(0,.48,1) if detail else (0,1)
            cols=(-1,-.5,0,.5,1) if detail else (-1,0,1)
            base=len(vertices)
            for v in rows:
                for side in cols:
                    lateral=width*(side*(.10+1.45*v-.66*v*v)+bend*v*v)
                    reach=length*v*(1.46-.46*v-.21*side*side)
                    height=y+h*level-drop*v*(.59+.41*v+.29*side*side)
                    az=angle+side*.96
                    value=c*(.74+.26*v)*(1-.24*side*side)
                    point(x+lean*level+reach*dx-lateral*dz,height,-d+reach*dz+lateral*dx,
                          (cos(az),1.1-.64*v,sin(az)),tile,(side+1)*.5,v,(value,)*3,1)
            grid(base,len(cols),len(rows))
    # Frame the two sight lines from the bar stool, retaining parallax on approach.
    for x,d,h in [(-14,25,9),(-10,26,6),(-7,24,8),(-4,28,5),(-1.3,25,7.8),
                  (4.8,28,6.8),(5.9,27,3.8),(11.9,26.5,7.7),(14,24,5.4),(18,27,9)]:
        fir(x,d,h,h*pick(.14,.168),8,True)
    for x,d,h in [(-2.6,23,2.7),(-1,24,1.8),(4.1,25.5,2.9),(5.4,25,1.6),
                  (9.9,27,2.4),(12,23,1.9)]:
        fir(x,d,h,h*.165,6,True)
    for row,(d0,span,count,tiers) in enumerate([(32,27,18,8),(37,31,21,7),
                                               (43,37,26,7),(50,43,33,6)]):
        for i in range(count):
            x=span*(2*(i+pick(.04,.96))/count-1)
            d=d0+pick(-1.9,1.9)
            slope=(x+3.4)/(d+3.9)
            gap=min(abs(slope-.413),abs(slope-.161))
            if row==0 and gap<.046:d-=1.4
            h=pick(5.2,10.6)+1.2*sin(.41*x+row)+.58*row
            if gap<.062 and row<3:h*=.46+.33*gap/.062
            fir(x,d,h,h*pick(.154,.197),tiers,row<2 and abs(x)<14)
    # Stagger the understorey along both viewing corridors. Avoid a row
    # of repeating trunks or a continuous screen of full-sized crowns.
    rng.seed(8391)
    for x,d,h,r in [
        (-.65,22.4,3.8,.76),(.35,21,2.1,.48),(1.6,24,4.7,.84),
        (2.65,23.4,2.8,.58),(2.3,26.8,5.3,.96),(.74,27,3.2,.69),
        (5.55,21.8,4.45,.87),(6.47,22.3,2.65,.53),(7.13,24.6,3.9,.76),
        (8.64,25,2.18,.5),(8.44,28.6,5.7,1.08),(9.52,30,3.1,.69),
        (10.48,30.7,4.8,.89),(11.72,31,2.75,.6),(12.48,32,5.1,.93),
        (6.34,26.5,1.72,.44),(7.81,22.9,1.35,.35),(9.34,23.4,3.5,.75)]:
        fir(x,d,h,r,7 if h>3 else 5,True)
    if len(vertices)>65535:raise ValueError("KRB2 vertex budget")
    print("Fir stand:",len(vertices),"vertices,",len(indices)//3,"triangles")
    return (struct.pack('<4I',0x3242524b,len(vertices),len(indices),0)
            +b''.join(struct.pack('<12f',*p) for p in vertices)
            +struct.pack('<%dI'%len(indices),*indices))

if __name__=="__main__":
    root=Path(__file__).resolve().parents[2]/'42/media/knox/winter'
    mesh=forest()
    tex=atlas()
    (root/'street.bin').write_bytes(mesh)
    (root/'canopy.png').write_bytes(tex)
