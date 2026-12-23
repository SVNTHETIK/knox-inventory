"""Holiday fir for Knox. Units in metres, +Z faces the room. One opaque draw.
Rebuilt by bake.py from the same standard text X header as the other bar assets.
"""
from io import BytesIO
from math import sin, cos, pi, tau
import random
import numpy as np
from PIL import Image, ImageDraw


def atlas():
    # 8x8 squares. 0..15 needles, 16..23 hardware, 24..31 baubles,
    # 32..39 wrapping, 40..47 textiles, 48..55 frost, 56..63 fairy lights.
    image = Image.new("RGB", (1024, 1024))
    rng = np.random.default_rng(433)
    ink = random.Random(1837)
    def wash(w,h):
        field = Image.fromarray(rng.normal(size=(h,w)).astype("f"))
        return np.asarray(field.resize((128,128), Image.Resampling.BICUBIC))
    y,x = np.mgrid[:128,:128] / 127.
    gold=(241,195,102)
    cream=(246,220,172)
    palette=[
        (22,53,51),(34,78,67),(40,82,74),(39,81,73),
        (43,83,70),(52,93,76),(52,96,81),(53,92,79),
        (56,100,77),(63,105,82),(60,101,93),(60,107,94),
        (61,104,89),(69,113,95),(77,116,94),(76,116,105),
        (77,46,29),(126,77,43),(26,48,41),(123,74,30),
        (162,100,40),(197,139,59),(225,170,75),(249,213,122),
        (183,30,31),(232,58,39),(225,152,52),(242,199,112),
        (54,130,135),(65,131,114),(204,212,208),(176,34,41),
        (145,36,37),(41,86,68),(183,138,88),(66,98,108),
        (161,42,37),(185,141,81),(42,92,75),(190,57,38),
        (170,31,34),(115,23,29),(213,65,41),(231,178,83),
        (234,207,146),(169,116,48),(50,97,75),(114,66,33),
        (123,153,148),(125,148,142),(153,174,171),(143,168,167),
        (157,175,169),(171,187,183),(182,200,193),(188,195,180),
        (252,183,81),(235,54,30),(245,203,111),(66,215,132),
        (250,197,86),(241,87,41),(108,161,246),(254,203,122)]
    for k,c in enumerate(palette):
        leaves=k<16 or 48<=k<56
        value = 1.+.037*wash(17,21)+.026*wash(128,128)+.036*wash(6,5)
        if leaves:
            # Painted washes, deep where the spray grows from the trunk.
            value *= .48+.66*y+.09*np.cos(5*x+3*y)+.08*wash(22,5)
        if k in (16,17):
            value += .15*wash(42,3)+.09*wash(98,7)
        if 19<=k<24 or 40<=k<48:
            value += .09*np.cos(10*x+6*y)+.043*wash(9,43)
        if 24<=k<32:
            # Silvered glass, tarnish near the neck.
            value *= .78+.23*np.cos(4*y-.76)+.19*y**5
        a=np.clip(value[:,:,None]*np.array(c),0,255).astype("uint8")
        tile=Image.fromarray(a)
        pen=ImageDraw.Draw(tile,'RGBA')
        if leaves:
            for j in range(7):
                xx=ink.uniform(-4,132)
                base=ink.randint(-27,40)
                drift=(xx-64)*.42
                for m in range(32):
                    t=ink.random()
                    X=xx+drift*t
                    Y=base+116*t
                    side=ink.choice((-1,1))
                    width=ink.uniform(3,14)*(1.12-.46*t)
                    h=ink.uniform(10,24)
                    tint=(166,186,154) if ink.random()>.43 else (11,42,37)
                    pen.polygon([(X,Y),(X+side*width,Y+h),(X+side*.22*width,Y+6)],tint+(ink.randint(22,71),))
        if 24<=k<32:
            # Hand-painted crescent highlights wrap around each glass shoulder.
            for u in (11,53,102):
                pen.polygon([(u,22),(u+6,19),(u+3,28),(u+1,36)],cream+(122,))
                pen.line((u-2,24,u-4,31),cream+(85,),2)
        if k in (24,27,28,31):
            for h in (47,52,75,80):
                pen.line((0,h,127,h),gold+(205,),2)
            for u in range(8,128,16):
                pen.polygon([(u,55),(u+6,64),(u,73),(u-6,64)],cream+(195,))
        if k in (32,33,35):
            for row in range(6):
                for col in range(6):
                    a,b=col*25+12*(row%2),row*25+2
                    for j in range(3):
                        w,h = 5*cos(pi*j/3),5*sin(pi*j/3)
                        pen.line((a-w,b-h,a+w,b+h),cream+(107,),1)
        if k in (34,36,37,38):
            for h in range(0,128,32):
                for line in [(h,0,h,128),(0,h,128,h)]:
                    pen.line(line,(61,37,20,71),6)
                    pen.line(line,gold+(103,),1)
        image.paste(tile,(k%8*128,k//8*128))
    out=BytesIO()
    image.convert("RGBA").save(out,format="PNG")
    return out.getvalue()


UP=np.array([0.,1.,0.])
def radial(a):
    return np.array([sin(a),0.,cos(a)])

def unit(v):
    return v/np.linalg.norm(v)


class Mesh:
    def __init__(self):
        self.pts=[]
        self.ids=[]

    def panel(self,pts,tile,out,uv=None,normals=None):
        pts=np.asarray(pts)
        if uv is None:
            uv=[(0,1),(1,1),(.5,0)] if len(pts)==3 else [(0,1),(1,1),(1,0),(0,0)]
        a,b,c=pts[:3]
        normal=np.cross(b-a,c-a)
        if np.linalg.norm(normal)<1e-8:
            return
        reverse=normal@out<0
        if normals is None:
            normals=[unit(normal)*(-1 if reverse else 1)]*len(pts)
        start=len(self.pts)
        for p,n,(u,v) in zip(pts,normals,uv,strict=True):
            self.pts.append((*p,*n,(tile%8+.06+u*.88)/8,(tile//8+.06+v*.88)/8))
        for i in range(1,len(pts)-1):
            order=(0,i+1,i) if reverse else (0,i,i+1)
            self.ids.append(tuple(start+j for j in order))

    def rod(self,a,b,width,tile,count=5,cap=True):
        axis=unit(b-a)
        x=unit(np.cross(axis,UP if abs(axis[1])<.95 else radial(0)))
        z=np.cross(axis,x)
        delta=[width*(cos(tau*i/count)*x+sin(tau*i/count)*z) for i in range(count)]
        for i,d in enumerate(delta):
            e=delta[i-1]
            self.panel([a+e,a+d,b+d,b+e],tile,d+e)
            if cap:
                self.panel([a,a+e,a+d],tile,-axis)
                self.panel([b,b+d,b+e],tile,axis)

    def jewel(self,center,r,h,tile,large):
        # Six long facets for the little lamps. Baubles have a painted
        # equator with a separate brass collar and hook.
        edges=9 if large else 5
        rings=[(0,1),(.72,.74),(1,.19),(.95,-.35),(.62,-.8),(0,-1)] if large else [(0,1),(1,.23),(.86,-.52),(0,-1)]
        for i in range(1,edges+1):
            prev=radial(tau*(i-1)/edges)
            face=radial(tau*i/edges)
            for j,((a,u),(b,v)) in enumerate(zip(rings,rings[1:])):
                axis=[a*prev+UP*u,a*face+UP*u,b*face+UP*v,b*prev+UP*v]
                uv=[((i-1)/edges,.5-.5*u),(i/edges,.5-.5*u),(i/edges,.5-.5*v),((i-1)/edges,.5-.5*v)]
                keep=[0,2,3] if a==0 else [0,1,2] if b==0 else [0,1,2,3]
                out=np.mean(axis,0)
                self.panel([center+axis[k]*[r,h,r] for k in keep],tile,out,[uv[k] for k in keep],
                           [unit(axis[k]+out*.33) for k in keep])

    def box(self,center,extent,turn,tile):
        x,z=radial(turn+pi/2),radial(turn)
        axes=np.array([x,UP,z])*np.array(extent)[:,None]/2
        for i in range(3):
            a,b=axes[(i+1)%3],axes[(i+2)%3]
            for sign in (-1,1):
                out=sign*axes[i]
                p=center+out
                self.panel([p-a-b,p+a-b,p+a+b,p-a+b],tile,out)

    def gift(self,x,z,w,h,d,turn,wrap,ribbon,base=0.,stacked=False):
        p=np.array([x,base,z])
        self.box(p+UP*(h*.47),(w,h*.94,d),turn,wrap)
        self.box(p+UP*(h*.925),(w+.009,h*.15,d+.009),turn,wrap)
        self.box(p+UP*(h*.50+.001),(.038,h+.0004,d+.012),turn,ribbon)
        self.box(p+UP*(h*.50+.002),(w+.012,h+.0006,.036),turn,ribbon)
        p=p+UP*(h+.003)
        if stacked:
            return  # the upper parcel sits across this knot
        for j in range(2):
            along=radial(turn+pi/2+j*pi)
            side=radial(turn+j*pi)*.013
            loop=[(0,.01),(.052,.057),(.079,.049),(.082,.022),(.067,.009),(0,.004)]
            vertices=[p+along*a+UP*b for a,b in loop]
            for a,b in zip(vertices,vertices[1:]):
                self.panel([a-side,b-side,b+side,a+side],ribbon,(a+b)*.5-p-along*.051-UP*.023)
        self.box(p+UP*.016,(.038,.029,.035),turn+.18,ribbon)

    def star(self,p):
        # Folded tin with a rolled edge and raised front and rear pyramids.
        unitX=radial(pi/2+.24)
        normal=radial(.24)
        rim=[p+(UP*cos(i*pi/5-.085)+unitX*sin(i*pi/5-.085))*(.146 if i%2==0 else .064) for i in range(10)]
        for i,r in enumerate(rim):
            q=rim[i-1]
            for sign in (-1,1):
                self.panel([p+normal*.052*sign,q+normal*.006*sign,r+normal*.006*sign],22 if i%2 else 20,normal*sign)
            self.panel([q-normal*.006,r-normal*.006,r+normal*.006,q+normal*.006],23,r+q-2*p)
        self.rod(p-UP*.151,p-UP*.033,.013,20,7)
        self.jewel(p+normal*.054,.026,.026,23,False)

    def spray(self,a,b,side,width,tile,rng,full):
        # One folded fan, with two outer spurs and a central descending tip.
        # Both halves are closed so backlit branches still have real thickness.
        axis=b-a
        height=unit(np.cross(axis,side))
        if height[1]<0:
            height=-height
        border=[(0,0),(.28,-.65),(.64,-1.03),(.59,-.60),(.86,-.76),
                (.78,-.31),(1.,0),(.82,.31),(.90,.73),(.62,.54),(.71,1.),(.32,.68)]
        if not full:
            border=[(0,0),(.39,-.78),(.82,-.95),(.71,-.43),(1.,0),(.74,.37),(.86,.88),(.4,.83)]
        contour=[]
        uv=[]
        for t,w in border:
            if w:
                t+=rng.uniform(-.026,.026)
            curve=width*(.23*sin(pi*t)-.19*abs(w))
            contour.append(a+axis*t+side*width*w+height*curve)
            uv.append((.5+.45*w,t))
        for sign in (-1,1):
            area=a+axis*.495+height*width*(.52 if sign==1 else -.24)
            for i,v in enumerate(contour):
                self.panel([area,contour[i-1],v],tile if sign==1 else tile%4,height*sign,
                           [(.5,.495),uv[i-1],uv[i]])

    def fir(self):
        rng=random.Random(92173)
        self.rod(UP*.02,UP*2.15,.048,16,8)
        for i in range(2):
            self.box(UP*(.036+i*.072),(.62,.072,.113),-.32+i*pi/2,17)
        for i in range(4):
            b=radial(-.32+i*pi/2)*.24
            self.rod(UP*.28,b+UP*(.104 if i%2 else .054),.019,16,4)
        # Trunk leans a little towards the boarded window. The tips reach
        # lower than the next pitch so the needle masses overlap in profile.
        for level,(low,radius,count) in enumerate([
            (.39,.747,12),(.63,.687,11),(.83,.607,10),(1.04,.531,10),
            (1.24,.464,9),(1.43,.394,8),(1.61,.32,7),(1.78,.232,6),
            (1.922,.172,5),(2.029,.109,5)]):
            base=level*2.4+rng.uniform(-.15,.15)
            for i in range(count):
                angle=base+tau*(i+rng.uniform(-.14,.14))/count
                out,side=radial(angle),radial(angle+pi/2)
                length=radius*rng.uniform(.897,1.114)
                width=radius*pi/count*1.14
                drop=.083+.51*length
                lean=np.array([.008*level,0.,.009*sin(level)])
                root=lean+UP*(low+drop+rng.uniform(-.036,.033))
                end=root+out*length-UP*(drop+rng.uniform(-.048,.052))+side*width*rng.uniform(-.23,.25)
                tint=rng.randint(3,10)
                self.spray(root,end,side,width*1.22,tint,rng,True)
                for sign in (-1,1):
                    a=.69*root+.31*end+side*sign*.18*width+UP*width*.35
                    b=end+side*sign*width*.95-out*length*rng.uniform(.045,.222)+UP*width*rng.uniform(-.29,.40)
                    self.spray(a,b,side,width*.59,rng.randint(6,15),rng,False)
        # Alternate clusters, leaving breathing room for the string. The little
        # stem above each hanging hook is part of the tree and carries the weight.
        rows = [
            (.434,(-1.26,-.59,.18,.99,1.94,3.68)),
            (.691,(-.95,-.165,.66,1.47,2.52,4.41)),
            (1.052,(-1.24,-.56,.27,1.12,2.15,3.78)),
            (1.398,(-1.15,-.13,.77,1.96,3.54)),
            (1.749,(-.79,.54,1.54,3.76)),
            (1.976,(-.15,2.48,4.75))]
        for level,(y,angles) in enumerate(rows):
            for i,a in enumerate(angles):
                size=.052-.004*level+rng.uniform(-.004,.003)
                centre=y+rng.uniform(-.045,.045)
                distance=.796-.383*(centre-.398)
                p=radial(a)*distance+np.array([.042*(centre-.32),centre,0.])
                h=size*(1.22 if (i+level)%3==0 else 1.)
                point=p+UP*(h+.047)
                stem=point-radial(a)*.196+UP*.093
                self.spray(stem,point+UP*.002,radial(a+pi/2),.052,rng.randint(9,15),rng,False)
                self.rod(p+UP*(h-.003),point+UP*.004,.0024,19,3,False)
                self.rod(p+UP*h*.91,p+UP*(h+.012),size*.232,21,5)
                tile=[24,27,25,28,31,26,30,24,27][(i+level*5)%9]
                self.jewel(p,size,h,tile,True)
        self.star(np.array([.073,2.284,0.]))
        # Hand-tied red ribbon beneath the star, repeated lower in the tree.
        for a,y,scale in [(.15,2.078,1.),(.59,1.198,.82),(-.67,.837,.79),(-.31,1.535,.66)]:
            p=radial(a)*(.791-.383*(y-.398))+np.array([.042*(y-.32),y,0.])
            for side in (-1,1):
                def bow(x,h,d):
                    return p+scale*(radial(a+pi/2)*side*x+UP*h+radial(a)*d)
                # The light catches the rolled edge and the valley inside the loop.
                loop=[(.008,.015,.006),(.115,.058,.018),(.123,.041,.046),(.095,-.024,.059),(.009,-.006,.013)]
                peak=bow(.068,.018,-.003)
                for j in range(len(loop)-1):
                    self.panel([peak,bow(*loop[j]),bow(*loop[j+1])],(42,40,41,40)[j],radial(a))
                self.panel([bow(.006,.009,.006),bow(.045,-.017,.026),bow(.078,-.111,.083),bow(.039,-.093,.082)],40,radial(a))
            self.box(p+radial(a)*.019,(scale*.048,scale*.039,scale*.037),a,40)

        # Fairy lights and woven cord. Keep the y/radius relation in sync
        # with the soft bounce term in room.frag.
        last=None
        for i in range(60):
            a=i*tau/13.6-.18
            y=.543+.0260*i+.061*cos(3*a+.44)
            r=.791-.383*(y-.398)+.017*sin(5*a)
            lean=np.array([.042*(y-.32),0.,0.])
            point=UP*y+radial(a)*r+lean
            if last is not None:
                # A shallow catenary between sockets; its middle dips
                # inside the silhouette, disappearing behind some tips.
                sag=UP*.023+radial(a-pi/13.6)*.008
                enter=(2*last+point)/3-sag
                leave=(last+2*point)/3-sag
                self.rod(last,enter,.0042,18,4,False)
                self.rod(enter,leave,.0042,18,4,False)
                self.rod(leave,point,.0042,18,4,False)
            last=point
            self.rod(point+UP*.004,point-UP*.019,.0098,19,5,False)
            self.jewel(point-UP*.031,.016,.021,56+((i*3+i//11)%8),False)
        self.gift(-.362,.397,.376,.247,.292,-.14,32,43,stacked=True)
        self.gift(-.33,.413,.257,.122,.203,.158,35,44,.249)
        self.gift(.000,.545,.235,.147,.207,.185,34,40)
        self.gift(.334,.417,.289,.188,.278,-.27,33,40)
        self.gift(.562,.170,.173,.289,.165,-.08,37,46)
        self.gift(-.551,.123,.163,.173,.184,-.14,38,44)
        self.gift(.223,.719,.161,.106,.135,.05,36,43)


def build(template):
    # The text X frame and materials match KnoxBarMesh and the scene loader.
    m=Mesh()
    m.fir()
    data=np.asarray(m.pts)
    if not np.isfinite(data).all() or data[:,6:].min()<0 or data[:,6:].max()>1:
        raise ValueError('Invalid fir geometry')
    head=template.read_text(encoding="ascii").split(" Mesh bar_stage_antlers {")[0]
    head=head.replace("Frame bar_stage_antlers {","Frame bar_fir {")
    def vectors(data):
        lines=[";".join(f"{x:.7f}" for x in v)+";" for v in data]
        return f"{len(lines)};\n"+",\n".join(lines)+";\n"
    count=len(m.ids)
    indices=f"{count};\n"+",\n".join(f"3;{a},{b},{c};" for a,b,c in m.ids)+";\n"
    body=(head+" Mesh bar_fir {\n"+vectors(data[:,:3]/1.22)+indices+
          "  MeshNormals {\n"+vectors(data[:,3:6])+indices+"  }\n  MeshMaterialList {\n1;\n"+
          str(count)+";\n"+"0,\n"*(count-1)+"0;\n   { KnoxMenuMat }\n  }\n"+
          "  MeshTextureCoords c1 {\n"+vectors(data[:,6:])+"  }\n }\n}\n")
    return body.encode('ascii')


def register(text):
    if 'model HolidayFir' in text or not text.endswith('}\n'):
        raise ValueError('Unexpected winter bar list')
    return text[:-2]+"""    model HolidayFir
    {
        mesh = knoxmenu/bar_fir,
        texture = knoxmenu/bar_fir,
        shader = knoxBar,
        scale = 1.0,
    }
}
"""
