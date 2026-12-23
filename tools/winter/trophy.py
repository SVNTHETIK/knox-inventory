"""White-tail trophy for the winter bar. Dimensions in millimetres, +Z into the room."""
from io import BytesIO
from math import pi, cos, sin
from random import Random
import numpy as np
from PIL import Image, ImageDraw

def atlas():
    r = np.random.default_rng(328)
    def noise(w,h):
        return np.asarray(Image.fromarray(r.standard_normal((h,w)).astype('f')).resize((1024,1024),Image.Resampling.BICUBIC))
    y,x=np.mgrid[:1024,:1024]
    grain=noise(1024,1024)*3.1+noise(470,360)*2.5+noise(170,90)*2
    washes=noise(28,19)*6+noise(83,40)*3+noise(53,12)*4
    field=grain+washes
    # Warm marrow and umber in the folds, bleached high planes.
    X,Y=(x-256)/1.24,180-y/1.24
    u=abs(X)
    dark=22*(u/180)**2+15*np.clip((-Y-152)/76,0,1)
    for a,b,w,h,k in [(104,121,34,32,55),(93,-40,28,40,44),(58,-130,15,68,31),
                      (38,-246,10,57,38),(120,30,36,26,54),(0,149,40,17,14)]:
        dark+=k*np.exp(-((u-a)/w)**2-((Y-b)/h)**2)
    bone=[226,207,172]+(field-dark)[:,:,None]*[.81,1.,1.05]
    # Occlusion follows the orbital roof and the slant of the cheek.
    # Preserve the forehead crest and the narrow ridge down the nose.
    brow=np.exp(-((u-121)/39)**2-((Y-62+.009*(u-125)**2)/14)**2)
    cheek=np.exp(-((u-95)/42)**2-((Y+72-.94*(u-93))/20)**2)
    ridge=np.exp(-(u/24)**2-((Y+85)/208)**2)
    bone*=(.79+.065*ridge-.15*brow-.14*cheek)[:,:,None]*[.985,1.,1.035]
    wood=noise(176,4)*9+noise(510,15)*6+noise(47,3)*10+grain+noise(9,8)*6
    shade=34*np.exp(-((x-768)/172)**2-((y-310)/305)**2)
    board=[103,60,39]+(wood-shade)[:,:,None]*[1.,.73,.49]
    pixels=np.where((x<512)[:,:,None],bone,board)
    # Material strips. Fibres run along the beams and their tips.
    strips=[(37,25,26),(74,46,34),(124,84,55),(168,129,86),(205,173,124),(235,215,174),
            (102,57,33),(134,80,48),(162,106,65),(189,140,91),(213,175,124),(239,210,161),
            (51,29,25),(79,40,24),(145,87,46),(171,126,69)]
    fibre=grain+noise(9,355)*7+noise(7,118)*6+noise(18,36)*5
    for i,c in enumerate(strips):
        yy,xx=divmod(i,8)
        tile=np.s_[736+yy*144:880+yy*144,xx*128:128+xx*128]
        tone=field if i in (0,1,2,3,4,5,15) else fibre
        pixels[tile]=c+tone[tile][:,:,None]*np.minimum(1,np.array(c)/110)
        if 1 <= i <= 4:  # inside the sockets, nasal recess and lateral bone
            pixels[tile]*=.77 if i<4 else .8
    tex=Image.fromarray(np.clip(pixels,0,255).astype('uint8'))
    brush=ImageDraw.Draw(tex,'RGBA')
    def seam(points,alpha):
        pts=[(round(256+a*1.24),round((180-b)*1.24)) for a,b in points]
        for width,c,offset in [(5,(95,56,28,alpha//3),0),(2,(255,239,197,alpha),2),(1,(77,46,24,alpha),0)]:
            brush.line([(a+offset,b) for a,b in pts],c,width)
    seam([(0,157),(-2,129),(3,121),(1,113),(4,109),(-1,103),(2,97),(-2,90),(1,83),(-2,73),(0,67),(-1,53),(2,42),(0,31),(-2,25),(1,20),(0,5),(2,-9),(0,-26),(1,-50),(-1,-93),(0,-125)],99)
    for s in (-1,1):
        for path,alpha in [([(0,-26),(12,-23),(16,-19),(21,-22),(29,-19),(35,-25),(39,-23),(56,-36),(67,-39)],88),
            ([(28,-20),(35,-43),(34,-59),(40,-83),(35,-120),(34,-144),(29,-168),(31,-204)],102),
            ([(95,123),(71,114),(53,99),(44,84),(28,72),(20,69)],64),
            ([(151,-21),(129,-39),(121,-54),(114,-55),(100,-72)],87)]:
            seam([(s*a,b) for a,b in path],alpha)
    seam([(-84,113),(-58,83),(-64,77),(-49,64),(-47,51),(-36,38)],163)
    seam([(-52,66),(-39,62),(-31,54)],126)
    seam([(79,-67),(58,-98),(62,-106),(43,-123)],123)
    for side in (-1,1):
        for i in range(70):
            a=r.uniform(12,104)
            b=r.uniform(-152,120)
            seam([(side*a,b),(side*(a-2),b-4),(side*(a-4),b-r.uniform(6,23))],int(r.uniform(8,28)))
    for i in range(1250):
        a,b=r.integers(10,1014),r.integers(0,727)
        brush.line((a,b,a+r.integers(-4,5),b+r.integers(1,13)),(49,27,17,int(r.integers(4,36))),int(r.integers(1,4)))
    out=BytesIO()
    tex.convert('RGBA').save(out,format='PNG')
    return out.getvalue()

def unit(x):
    return x/np.linalg.norm(x)

def geometry():
    faces=[]
    rng=Random(72)
    def face(points,mat='bone',toward=(0,0,1),uv=None):
        pts=np.array(points,float)
        if uv is None:
            if mat=='bone':
                uv=np.stack((256+1.24*pts[:,0],1.24*(180-pts[:,1])),1)
            elif mat=='walnut':
                uv=np.stack((768+1.07*pts[:,0],1.19*(174-pts[:,1])),1)
            else:
                uv=np.array([(64+53*cos(a),70+51*sin(a)) for a in np.arange(len(points))*2*pi/len(points)])
        if isinstance(mat,int):
            uv=np.array(uv)+(128*(mat%8),736+144*(mat//8))
        for i in range(1,len(points)-1):
            ids=[0,i,i+1]
            a,b,c=pts[ids]
            n=np.cross(b-a,c-a)
            if np.linalg.norm(n)<.00001:continue
            if np.dot(n,toward)<0:
                ids.reverse()
                n=-n
            faces.append((pts[ids],unit(n),uv[ids]/1024))
    def band(a,b,mat,center=None):
        for i in range(len(a)):
            q=[a[i-1],a[i],b[i],b[i-1]]
            face(q,mat,(0,0,1) if center is None else np.mean(q,0)-center)
    # A scalloped, double chamfer walnut shield.
    half=[(0,154),(106,128),(183,112),(203,92),(198,42),(183,21),(181,-166),(184,-211),
          (177,-266),(137,-309),(74,-355),(0,-423)]
    outline=half+[(-x,y) for x,y in half[-2:0:-1]]
    last=None
    for k,z,mat in [(1,0,12),(1,28,12),(.965,37,14),(.941,37,13),(.925,34,12),(.907,41,14)]:
        ring=[(x*k,(y+125)*k-125,z) for x,y in outline]
        if last:band(last,ring,mat,(0,-125,-160))
        last=ring
    for i,p in enumerate(ring):face([(0,-125,41),ring[i-1],p],'walnut')

    def limb(path,materials,sides=8,bark=0):
        old=None
        axis=np.array([0.,0.,1.])
        for i,(*xyz,radius) in enumerate(path):
            center=np.array(xyz)
            tan=unit(np.subtract(path[min(i+1,len(path)-1)][:3],path[max(0,i-1)][:3]))
            if abs(np.dot(axis,tan))>.98:axis=np.array([1.,0.,0.])
            u=unit(np.cross(tan,axis))
            axis=np.cross(u,tan)
            loop=[]
            for j in range(sides):
                a=(j+.21)*2*pi/sides
                r=radius*(1+bark*(.6*cos(a*5)+.4*rng.uniform(-1,1)))
                loop.append(center+r*(cos(a)*axis+sin(a)*u))
            if old is not None:
                for j in range(sides):
                    q=[old[j-1],loop[j-1],loop[j],old[j]]
                    v=9+((j*23)%74)
                    face(q,materials[i-1],np.mean(q,0)-(center+prev)*.5,[(7,v),(121,v),(121,v+42),(7,v+42)])
            if i==0:face(loop,materials[0],-tan)
            old,prev=loop,center
        face(loop,materials[-1],tan)

    limb([(0,14,35,69),(0,14,92,67),(0,14,125,49)],[12,2],12)
    # Bone plates, continuous from the crown down the bridge.
    for sign in (-1,1):
        def p(x,y,z):
            return np.array([sign*x,y,z],float)
        def panel(*v,mat='bone',toward=(0,0,1)):
            face(v,mat,toward)
        def branch(path,colors,n=8,rough=.055):
            limb([(x*sign,y,z,r) for x,y,z,r in path],colors,n,rough)
        bridge=[
            (157,106,38,151,108,67,133,98),
            (136,159,47,133,158,90,116,132),
            (99,192,50,98,190,95,89,167),
            (54,202,48,55,199,83,56,180),
            (5,218,42,10,212,74,13,186),
            (-29,236,36,-26,224,70,-24,196),
            (-66,247,36,-65,239,57,-60,209),
            (-115,265,34,-112,254,51,-105,225),
            (-163,285,32,-165,271,48,-156,236),
            (-214,300,30,-214,284,43,-205,247),
            (-244,308,22,-245,297,32,-236,278),
            (-269,309,14,-259,302,21,-250,294)]
        C=[];M=[];E=[]
        for i,(y,z,a,b,c,d,e,f) in enumerate(bridge):
            C.append(p(0,y,z))
            M.append(p(a,b,c))
            E.append(p(d,e,f))
            if i:
                panel(C[i-1],C[i],M[i],M[i-1])
                panel(M[i-1],M[i],E[i],E[i-1])
        # Recessed brass pins at the shoulders of the board.
        for x,y in [(171,88),(143,-244)]:
            branch([(x,y,39,7),(x,y,44,7),(x,y,46,5)],[12,15],8,0)
        # Orbit set into the side of the cranium. Brow overhangs the upper seam.
        A=[E[2],p(130,96,151),p(163,73,125),p(169,36,101),p(161,0,112),
           p(139,-28,130),p(106,-39,153),E[5],E[4],E[3]]
        B=[p(99,60,172),p(129,72,151),p(149,58,125),p(156,35,114),p(149,10,113),
           p(132,-9,131),p(110,-16,151),p(90,-5,172),p(87,15,181),p(90,41,178)]
        band(A,B,'bone')
        # Recess along the lateral axis. No spherical eyeball or raised ring.
        centre=p(116,26,150)
        inner=[v*.91+centre*.09+p(-4,-2,-9) for v in B]
        deep=[v*.72+centre*.28+p(-23,2,-47) for v in B]
        band(B,inner,3)
        band(inner,deep,1)
        for i in range(len(B)):
            panel(deep[i-1],deep[i],p(76,31,76),mat=0)
        top=p(124,109,91)
        panel(E[1],E[2],A[1],top)
        panel(top,A[1],A[2])
        panel(E[0],E[1],top)
        # Cheekbone, preorbital recess and two fluted maxillary plates.
        cheek=[E[5],A[6],p(100,-62,158),p(77,-99,177),p(60,-85,204),E[6]]
        pit=[p(73,-37,194),p(96,-43,172),p(87,-60,170),p(72,-92,188),p(68,-70,195),p(66,-57,200)]
        band(cheek,pit,'bone')
        for i in range(6):panel(pit[i-1],pit[i],p(73,-60,159),mat=2 if i in (0,1,2) else 3)
        side=[A[5],p(119,-63,129),p(99,-99,142),p(86,-143,151),p(72,-168,163),
              p(63,-205,182),p(57,-260,208),p(49,-322,239),p(35,-365,257)]
        panel(A[6],side[0],side[1],cheek[2])
        panel(cheek[2],side[1],side[2],cheek[3])
        panel(cheek[3],cheek[4],E[7])
        panel(cheek[4],E[6],E[7])
        panel(cheek[3],side[2],side[3],E[7])
        # Small foramen just under the lacrimal ridge.
        outer=[E[7],side[3],side[4],E[8]]
        ledge=[p(64,-129,207),p(72,-134,192),p(68,-144,192),p(61,-139,207)]
        band(outer,ledge,'bone')
        for k in range(4):panel(ledge[k-1],ledge[k],p(63,-136,183),mat=2 if k<2 else 3)
        panel(E[8],side[4],side[5],E[9])
        # Split premaxilla rails wrap a single long nasal aperture.
        rim=[E[9],p(47,-253,256),p(40,-312,268),p(26,-348,274),p(14,-373,270)]
        for i in range(4):panel(rim[i],side[5+i],side[min(8,6+i)],rim[i+1])
        panel(E[9],E[10],rim[1],mat=3)
        lip=[C[-1],M[-1],E[-1],E[10],rim[1],rim[2],rim[3],rim[4],p(0,-351,256)]
        floor=p(0,-288,225)
        recess=[.79*v+.21*floor+p(0,0,-12) for v in lip]
        for i in range(len(lip)-1):
            panel(lip[i],lip[i+1],recess[i+1],recess[i],mat=2 if i<4 else 3)
            panel(recess[i],recess[i+1],floor,mat=0)
        # Small rolled edges within the nose catch a little light.
        branch([(26,-330,249,3),(20,-311,253,5),(21,-294,256,5),(27,-284,255,1)],[2,3,2],5)
        # Return surfaces and the arch behind the sockets.
        edge=[C[0],M[0],E[0],top,A[2],A[3],A[4]]+side+[rim[4]]
        back=[p(v[0]*sign*.77,v[1]*.90, max(52,v[2]-84)) for v in edge]
        for i in range(1,len(edge)):
            panel(edge[i-1],edge[i],back[i],back[i-1],mat=3 if i<8 else 4,toward=(sign,1 if i<4 else -.1,.12))
            panel(back[i-1],back[i],p(0,back[i][1],back[i][2]-12),p(0,back[i-1][1],back[i-1][2]-12),mat=2,toward=(0,0,-1))
        branch([(140,43,78,10),(140,2,69,10),(128,-33,81,12),(92,-72,101,16),(72,-108,134,11)],[3,4,3,3])
        # Pedicles, knotted burrs, sweeping beam and forward-curving points.
        branch([(72,95,101,36),(92,136,110,29),(106,161,117,30)],[4,3],10)
        branch([(99,148,114,29),(102,153,115,40),(107,162,117,38),(112,168,120,28)],[6,8,7],17,.16)
        for j in range(8):
            a=2*pi*j/8
            x,z=34*cos(a),34*sin(a)
            branch([(101+x,154-x*.36,115+z,5),(108+x,164-x*.36,117+z,4),(118+x*.7,178-x*.29,121+z*.75,1.3)],[8,7],5)
        h=sign*9
        branch([(103,156,117,28),(132,187,115,26),(193,215,101,25),(264,232,99,23),
                (345,256,111,21),(410,288,153,19),(451+h,324,215,16),(472+h,334,288,14),
                (462+h,336,356,11),(438+h,340,416,7),(397+h,320+h,457,1.3)],
               [6,7,7,7,8,8,8,9,10,11],10)
        branch([(160,197,110,19),(171,233,139,15),(160,276,167,11),(142,311+h,181,7),(111,349+h,202,1.2)],[7,8,9,11])
        branch([(240,224,98,21),(257,260,93,18),(264,317,100,15),(260,379,120,12),(244,433+h,153,8),(211+h,471+h,199,1.2)],[7,8,8,9,11])
        branch([(332,248,112,19),(352,290,108,16),(359,345,114,14),(353+h,399,123,11),(337+h,441-h,149,7),(303+h,476-h,173,1.2)],[7,8,9,10,11])
        branch([(417,296,170,15),(456+h,330,168,14),(493+h,362,151,10),(518+h,398-h,147,6),(528+h,428-h,157,1.1)],[8,8,9,11])
    limb([(0,-259,282,3),(0,-307,257,2),(0,-359,256,4)],[2,3],5)
    # Retain facets at the cut edges, soften shallow transitions.
    local={}
    for pts,n,uv in faces:
        for v in pts:
            local.setdefault(tuple(v),[]).append(n)
    smooth=[]
    for pts,n,uv in faces:
        normals=[]
        for v in pts:
            near=[m for m in local[tuple(v)] if n@m>.83]
            normals.append(unit(1.7*n+np.mean(near,0)))
        smooth.append((pts,np.array(normals),uv))
    return smooth


def build(template):
    # Reuse the text X header and its single standard material declaration.
    head=template.read_text(encoding="ascii").split(" Mesh bar_stage_antlers {")[0]
    faces=geometry()
    count=len(faces)
    xyz,n,uv=[np.vstack(part) for part in zip(*faces)]
    if not np.isfinite(xyz).all() or not np.isfinite(n).all() or uv.min()<0 or uv.max()>1:
        raise ValueError("Invalid trophy geometry")
    def vectors(data):
        lines=[";".join(f"{x:.8f}" for x in v)+";" for v in data]
        return f"{len(lines)};\n"+",\n".join(lines)+";\n"
    indices=f"{count};\n"+",\n".join(f"3;{i},{i+1},{i+2};" for i in range(0,len(xyz),3))+";\n"
    body=(head+" Mesh bar_stage_antlers {\n"+vectors(xyz/1220.)+indices+
          "  MeshNormals {\n"+vectors(n)+indices+"  }\n  MeshMaterialList {\n1;\n"+
          str(count)+";\n"+"0,\n"*(count-1)+"0;\n   { KnoxMenuMat }\n  }\n"+
          "  MeshTextureCoords c1 {\n"+vectors(uv)+"  }\n }\n}\n")
    return body.encode("ascii")

def register(text):
    old="mesh = knoxmenu/bar_stage_antlers,\n        texture = knoxmenu/bar_stage,"
    if text.count(old)!=1:
        raise ValueError("Unexpected wall trophy entry")
    return text.replace(old,old.replace("bar_stage,","bar_trophy,"))

