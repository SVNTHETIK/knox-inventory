import java.awt.BasicStroke;
import java.awt.Color;
import java.awt.Font;
import java.awt.Graphics2D;
import java.awt.RenderingHints;
import java.awt.image.BufferedImage;
import java.io.IOException;
import java.util.Arrays;
import java.util.Random;

/** The mount above the jukebox, 13 Dec, author. The old shield and rack
 * are in metres. Carve the skull in mm in its own frame, then rake it out
 * from the wall. Keep the beam tips clear of the wire and the bulbs. */
final class BarBuck extends MenuGen {
    private static final int ATLAS = 1024;
    private static final double TAU = Math.PI * 2;
    private static final Xf HEAD = Xf.move(0, .002, .149).mul(Xf.rotX(-25));
    private final Mesh mesh = new Mesh();
    private final Random r = new Random(1901);

    static void build() throws IOException {
        BarBuck b = new BarBuck();
        b.atlas();
        b.shield();
        b.skull();
        for (int s : new int[] {-1,1}) {
            b.teeth(s);
            b.rack(s);
        }
        barFinish(b.mesh, "bar_antlers");
    }

    private static double[] picture(int x, int y, int w, int h) {
        return new double[] {(x+1.)/ATLAS, (y+h-1.)/ATLAS, (x+w-1.)/ATLAS, (y+1.)/ATLAS};
    }

    private static final double[] WALNUT = picture(752,8,264,370), BRASS = picture(757,399,40,44),
        SHADOW = picture(824,399,40,44), ENAMEL = picture(890,399,40,44), TIP = picture(950,399,40,44);

    private static int pigment(double red, double green, double blue, double k) {
        return 0xff000000 | ((int)Math.min(255, red*k)<<16) | ((int)Math.min(255, green*k)<<8) | (int)Math.min(255, blue*k);
    }

    private static double sq(double x) { return x*x; }
    private static double stain(double x,double y,double w,double h) { return Math.exp(-sq(x/w)-sq(y/h)); }

    private void atlas() throws IOException {
        BufferedImage im = new BufferedImage(ATLAS,ATLAS,BufferedImage.TYPE_INT_RGB);
        Random grain = new Random(912);
        for (int j=0; j<512; ++j) {
            for (int i=0; i<ATLAS; ++i) {
                double d = grain.nextDouble()-.5;
                double n = fbm(i/27.,j/29.,64,473,4)-.5;
                int col;
                if (i<320) {
                    // The recesses under the brow and in the broken nose are
                    // tea-stained. White, porous bone on the exposed ridges.
                    double x = Math.abs(i-160), y = 143-j;
                    double k = 1 + .26*n + .09*d;
                    k *= 1-.64*stain(x-82,y-9,24,29)-.34*stain(x-55,y+59,14,31)
                        -.20*stain(x-27,y-22,10,40)-.25*stain(x-69,y+130,12,53);
                    k *= 1-.76*stain(x-12,y+258,11,45)-.32*stain(x,y+293,11,43);
                    if (grain.nextDouble()<.027) k*=.73;
                    col = pigment(220,204,165,k);
                } else if (i<740) {
                    // Long weathered grooves growing paler towards each polished tip.
                    double t = j/511.;
                    double q = i+7*Math.sin(t*7)+15*fbm(i/43.,j/77.,64,335,3);
                    double vein = fbm(q/5.,j/71.,64,293,4);
                    double k = 1+(.75*(vein-.5)+.2*n+.09*d)*(1-.72*t);
                    if (vein<.32) k *= .76 + .24*t;
                    col = pigment(116+110*t,83+120*t,51+110*t,k);
                } else if (j<388) {
                    double u = i+23*fbm(i/52.,j/89.,64,153,3);
                    double k = .66+.61*fbm(u/14.,j/110.,64,738,3)+.12*d+.13*Math.sin(u*1.85);
                    col = pigment(83,43,24,k);
                } else {
                    double k = .97+.16*d+.33*n;
                    col = i<812 ? pigment(167,113,49,k) : i<878 ? pigment(58,39,26,k)
                        : i<940 ? pigment(164,132,88,k) : pigment(222,207,167,k);
                }
                im.setRGB(i,j,col);
            }
        }
        Graphics2D g=im.createGraphics();
        g.setRenderingHint(RenderingHints.KEY_ANTIALIASING,RenderingHints.VALUE_ANTIALIAS_ON);
        g.setStroke(new BasicStroke(.86f));
        fracture(g,grain,160,52,162,183,59,2.1);
        fracture(g,grain,162,183,216,215,22,1.3);
        fracture(g,grain,162,183,107,208,22,1.3);
        fracture(g,grain,162,183,160,333,32,1);
        fracture(g,grain,160,333,161,402,26,.7);
        fracture(g,grain,118,86,139,141,12,1.3);
        fracture(g,grain,196,255,177,279,12,.9);
        for (int s : new int[] {-1,1}) {
            fracture(g,grain,160+17*s,220,160+32*s,316,33,1.2);
            fracture(g,grain,160+32*s,316,160+14*s,362,13,1.4);
            for (int j : new int[] {116,121}) {
                g.setColor(new Color(72,49,32,154));
                g.fillOval(160+30*s-2,j,4,4);
            }
        }
        g.setColor(new Color(170,124,62));
        g.fillRect(748,449,272,60);
        g.setColor(new Color(55,33,20));
        g.drawRect(751,452,265,54);
        g.setFont(new Font("Serif",Font.BOLD,22));
        centred(g,"KNOX COUNTY",884,477);
        g.setFont(new Font("Serif",Font.PLAIN,17));
        centred(g,"NOV.  1978",884,498);
        g.dispose();
        for (int y=0;y<512;y++) for (int x=0;x<ATLAS;x++) im.setRGB(x,1023-y,im.getRGB(x,y));
        save(im,"textures/knoxmenu/bar_buck.png");
    }

    private void fracture(Graphics2D g, Random rand, int x, int y, int endX, int endY, int count, double amp) {
        int a=x,b=y;
        for(int i=1;i<=count;i++) {
            double t = (double)i/count;
            int c = (int)Math.round(x+t*(endX-x)+amp*(rand.nextDouble()*2-1));
            int d = (int)Math.round(y+t*(endY-y)+amp*(rand.nextDouble()*2-1));
            g.setColor(new Color(250,229,202,157));
            g.drawLine(a+1,b,c+1,d);
            g.setColor(new Color(78,55,37,165));
            g.drawLine(a,b,c,d);
            a=c; b=d;
        }
    }

    private void shield() {
        // Scalloped shoulders and a double routed edge. Crown and toe are
        // solid even from the narrow side views through the broken window.
        double[][] half = {{0,.174},{.033,.164},{.066,.146},{.100,.137},{.147,.136},{.164,.13},
            {.166,.088},{.153,.047},{.14,.005},{.144,-.056},{.151,-.11},{.151,-.16},
            {.144,-.201},{.122,-.241},{.091,-.274},{.042,-.303},{0,-.331}};
        int n=(half.length-1)*2;
        double[][] rings={{.978,-.010},{1,-.005},{1,.012},{.98,.017},{.944,.017},{.931,.022},{.914,.033}};
        for(int i=0;i<n;i++) {
            double[][] pts = new double[2][];
            for(int j=0;j<2;j++) {
                int k=i+j;
                double[] p=half[Math.min(k,n-k)];
                pts[j]=new double[] {k>n/2?-p[0]:p[0],p[1]+.06};
            }
            double[] a=pts[0],b=pts[1];
            for(int j=1;j<rings.length;j++) {
                double[] h=rings[j-1],k=rings[j];
                mesh.quad(edge(a,h),edge(a,k),edge(b,k),edge(b,h),j==4?BRASS:WALNUT);
            }
            double[] A=edge(a,rings[6]),B=edge(b,rings[6]);
            mesh.tri(new double[]{0,-.06,.033},B,A,wood(0,-.06),wood(B[0],B[1]),wood(A[0],A[1]));
        }
        mesh.box(.146,.032,.006,Xf.move(0,-.232,.036),picture(748,449,272,60),SHADOW);
        for(int s:new int[]{-1,1}) {
            barLathe(mesh,10,new double[][] {{0,.0036},{.002,.003},{.003,.001}},
                Xf.move(s*.064,-.232,.039).mul(Xf.rotX(90)),BRASS,true,false);
            barLathe(mesh,12,new double[][] {{0,.008},{.003,.006},{.004,.003}},
                Xf.move(s*.116,.089,.033).mul(Xf.rotX(90)),BRASS,true,false);
        }
        barLathe(mesh,12,new double[][] {{.03,.057},{.078,.047},{.106,.037}},
            Xf.rotX(90),SHADOW,true,false);
    }

    private static double[] wood(double x,double y) { return new double[] {(886+x*724)/ATLAS,(145-y*701)/ATLAS}; }
    private static double[] edge(double[] p,double[] k) { return new double[] {p[0]*k[0],p[1]*k[0]-.06,k[1]}; }

    // Blended solids for the calvarium and maxilla. Keep the two orbital
    // bowls, infraorbital fossae, nasal aperture and cheek arches as real
    // undercuts, including their dark reverse faces.
    private static double oval(double x,double y,double z,double a,double b,double c) {
        return (Math.sqrt(sq(x/a)+sq(y/b)+sq(z/c))-1)*Math.min(a,Math.min(b,c));
    }

    private static double join(double a,double b,double r) {
        double k=Math.max(0,1-Math.abs(a-b)/r);
        return Math.min(a,b)-.25*r*k*k;
    }

    private static double hollow(double a,double b,double r) { return -join(-a,b,r); }

    private static double shape(double X,double y,double z) {
        double x = Math.abs(X);
        double h = oval(x,y-37,z+8,78,73,71);
        h = join(h,oval(x-30,y-23,z-36,53,71,38),14);
        h = join(h,oval(x-79,y-12,z-10,46,54,49),13);
        h = join(h,oval(x-47,y+72,z+2,24,100,51),15);
        h = join(h,oval(x-52,y+104,z+35,15,67,28),12);
        // Long paired nasal blades, splayed at their roots.
        double mid = z-.112*y;
        h = join(h,oval(x,y+91,mid-13,55,146,50),16);
        h = join(h,oval(x-12,y+147,mid-52,20,110,15),11);
        h = join(h,oval(x-26,y+202,mid-2,15,99,27),12);
        h = join(h,oval(x-17,y+284,mid-4,10,36,17),9);
        h = join(h,oval(x-53,y+118,z+48,12,58,14),7);
        // Open the occipital and cheek recesses.
        h = hollow(h,oval(x-86,y+34,z+40,28,63,38),12);
        h = hollow(h,oval(x-39,y+44,z+61,24,49,20),9);
        // Oblique, round open orbits: canted to the sides rather than dead ahead.
        double u=(x-91)*.8-(z-34)*.6, v=(x-91)*.6+(z-34)*.8;
        h = hollow(h,oval(u,y-11,v,33,36,62),5);
        h = hollow(h,oval(x-83,y-10,z+7,27,29,25),7);
        h = hollow(h,oval(x-52,y+54,z-56,15,29,21),8);
        h = hollow(h,oval(x-41,y+133,z-26,15,28,23),7);
        h = hollow(h,oval(x-19,y+254,mid-19,13,77,32),5);
        h = hollow(h,oval(x,y+277,mid-19,20,63,39),7);
        h = hollow(h,oval(x,y+286,mid+4,11,63,20),7);
        // Asymmetric loss at the fragile ends of the nasal bones.
        h = hollow(h,oval(X+21,y+253,z-19,19,32,17),3);
        h = hollow(h,oval(X-23,y+322,z+22,16,15,20),3);
        return h;
    }

    private static double[] unit(double a,double b,double c) {
        double k=1/Math.max(1.e-10,Math.sqrt(a*a+b*b+c*c));
        return new double[] {a*k,b*k,c*k};
    }

    // One vertex per mixed lattice cell, at the mean of the edge crossings.
    // Neighbouring cells share normals from the analytic field.
    private void skull() {
        int step=6, nx=49, ny=80, nz=35, plane=nx*ny;
        int[] stride={1,nx,plane};
        int[] id=new int[nx*ny*nz];
        double[] a=new double[id.length];
        Arrays.fill(id,-1);
        for(int k=0;k<nz;k++) for(int j=0;j<ny;j++) for(int i=0;i<nx;i++) {
            a[i+j*nx+k*plane]=shape(-144+i*step,-336+j*step,-102+k*step);
        }
        int[] corner={0,1,nx,1+nx,plane,plane+1,plane+nx,plane+nx+1};
        for(int k=0;k<nz-1;k++) for(int j=0;j<ny-1;j++) for(int i=0;i<nx-1;i++) {
            int p=i+j*nx+k*plane;
            double x=0,y=0,z=0;
            int n=0;
            for(int c=0;c<8;c++) {
                int q=p+corner[c];
                for(int d=0;d<3;d++) {
                    if((c & (1<<d))!=0) continue;
                    double A=a[q],B=a[q+stride[d]];
                    if((A<0)==(B<0)) continue;
                    double t=A/(A-B);
                    x+=(c&1)+(d==0?t:0); y+=((c>>1)&1)+(d==1?t:0); z+=((c>>2)&1)+(d==2?t:0);
                    ++n;
                }
            }
            if(n==0) continue;
            x=(i+.02+.96*x/n)*step-144; y=(j+.02+.96*y/n)*step-336; z=(k+.02+.96*z/n)*step-102;
            double[] nor=unit(shape(x+1,y,z)-shape(x-1,y,z),shape(x,y+1,z)-shape(x,y-1,z),
                shape(x,y,z+1)-shape(x,y,z-1));
            double[] pos=HEAD.point(x*.001,y*.001,z*.001);
            double[] normal=dirOf(HEAD,HEAD.point(0,0,0),nor[0],nor[1],nor[2]);
            // Unfold the flanks so the grain follows the jaw in profile.
            double side = Math.copySign(clamp(Math.abs(x)/31),x);
            double u = 160+x + side*(21*clamp((49-z)/89)+.018*(40-z));
            id[p]=mesh.vert(pos,normal,u/ATLAS,(143-y)/ATLAS);
            for(int d=0;d<3;d++) {
                if((a[p]<0)==(a[p+stride[d]]<0)) continue;
                int s=stride[(d+1)%3],t=stride[(d+2)%3];
                if(a[p]>0) { int tmp=s; s=t; t=tmp; }
                int A=id[p],B=id[p-s],C=id[p-s-t],D=id[p-t];
                mesh.tris.add(new int[]{A,B,C});
                mesh.tris.add(new int[]{A,C,D});
            }
        }
    }

    private void teeth(int s) {
        for(int i=0;i<6;i++) {
            Xf tooth=HEAD.mul(Xf.move(s*(.056-i*.001),-.073-i*.017,-.052))
                .mul(Xf.rotX(-93)).mul(Xf.rotZ(-s*(16+i*.9)));
            // Paired enamel cusps on the underside of each upper molar.
            barLathe(mesh,8,new double[][] {{0,.008},{.011,.0081},{.019,.0077}},
                tooth,ENAMEL,true,false);
            for(int k:new int[]{-1,1})
                barLathe(mesh,7,new double[][] {{.016,.0042},{.021,.0039},{.023+r.nextDouble()*.002,.0021}},
                    tooth.mul(Xf.move(k*.0037,0,0)),TIP,true,false);
        }
    }

    private void rack(int s) {
        boolean right=s>0;
        // White-tail buck: the beams sweep sideways, then curve forward and
        // back towards each other. Small difference in each fork and height.
        beam(s,16,3,.03,false,new double[][] {
            {.049,.065,.127,.027},{.068,.101,.121,.023},{.093,.131,.119,.024},
            {.134,.158,.131,.022},{.196,.181,.151,.021},{.256,.203,.171,.021},
            {.304,.229,.204,.019},{.336,.261,.254,.017},{.343,.281,.312,.014},
            {.321,.302,.366,.011},{.277,.326,.409,.008},{.224,right?.347:.334,.433,.0045},
            {.180,right?.373:.349,.448,.0011}});
        beam(s,10,2,.23,false,new double[][] {
            {.119,.146,.127,.015},{.124,.175,.146,.014},{.119,.218,.167,.011},
            {.109,right?.252:.265,.182,.008},{.099,right?.285:.304,.196,.004},
            {.097,right?.309:.337,.207,.0009}});
        beam(s,11,3,.24,false,new double[][] {
            {.235,.192,.163,.0187},{.246,.221,.154,.018},{.262,.273,.142,.015},
            {.259,.333,.145,.013},{.246,.383,.161,.011},{.232,.414,.183,.007},
            {.221,right?.473:.441,.217,.0029},{.221,right?.493:.453,.229,.0009}});
        beam(s,11,3,.25,false,new double[][] {
            {.312,.235,.213,.016},{.331,.261,.209,.0155},{.351,.301,.214,.014},
            {.381,.353,.226,.012},{.402,right?.416:.388,.243,.01},
            {.404,right?.448:.420,.259,.006},{.40,right?.487:.435,.278,.0027},
            {.393,right?.504:.448,.289,.0009}});
        if(right) {
            beam(s,10,2,.36,true,new double[][] {
                {.338,.278,.314,.014},{.352,.301,.33,.012},{.353,.326,.349,.010},
                {.352,.359,.358,.009}});
        } else {
            beam(s,10,2,.42,false,new double[][] {
                {.338,.278,.314,.014},{.352,.307,.33,.011},{.351,.345,.339,.008},
                {.346,.386,.36,.004},{.334,.412,.376,.0009}});
        }
        // Knobbly burr just beyond each pedicle.
        Xf base=Xf.move(s*.072,.104,.121).mul(Xf.rotZ(-s*36));
        barLathe(mesh,22,new double[][] {{-.024,.021},{-.009,.025},{-.005,.031},{.003,.033},{.009,.024}},
            base,picture(349,11,310,88),false,false);
        for(int i=0;i<15;i++) {
            double a=TAU*i/15, h=.005+r.nextDouble()*.005;
            Xf nugget=base.mul(Xf.move(Math.cos(a)*.03,-.003,Math.sin(a)*.03));
            barLathe(mesh,6,new double[][] {{-h,.002},{-.002,.005},{.002,.005},{h,.002}},
                nugget,picture(350+i*13,36,39,113),true,true);
        }
    }

    private static double[] cross(double[] a,double[] b) {
        return unit(a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]);
    }

    // Parallel-transport the section round each tine. Uneven corrugations
    // run lengthwise from the burr and fade out at the rubbed tips.
    private void beam(int side,int sides,int slices,double start,boolean broken,double[][] nodes) {
        int n=(nodes.length-1)*slices;
        double[][] path=new double[n+1][4];
        for(int i=0;i<=n;i++) {
            int k=Math.min(i/slices,nodes.length-2);
            double t=i/(double)slices-k;
            for(int j=0;j<4;j++) {
                double a=nodes[Math.max(k-1,0)][j],b=nodes[k][j],c=nodes[k+1][j],d=nodes[Math.min(k+2,nodes.length-1)][j];
                path[i][j]=b+.5*t*(c-a+t*(2*a-5*b+4*c-d+t*(3*b-a-3*c+d)));
            }
            path[i][0]*=side;
        }
        double[] radial={0,0,1}, tangent=null;
        int[][] ids=new int[n+1][sides+1];
        for(int i=0;i<=n;i++) {
            double[] p=path[i],a=path[Math.max(0,i-1)],b=path[Math.min(n,i+1)];
            double dist=Math.sqrt(sq(b[0]-a[0])+sq(b[1]-a[1])+sq(b[2]-a[2]));
            double slope=(a[3]-b[3])/dist;
            tangent=unit(b[0]-a[0],b[1]-a[1],b[2]-a[2]);
            double[] other=cross(tangent,radial);
            radial=cross(other,tangent);
            double u=(double)i/n;
            for(int j=0;j<=sides;j++) {
                double v=(double)j/sides,angle=v*TAU;
                double groove=Math.sin(6*angle+8*u)+.62*Math.sin(9*angle+u*5)+.46*Math.cos(3*angle-3*u);
                double radius=p[3]*(1+(.05-.035*u)*groove);
                double jag=broken && i==n ? .005*Math.sin(angle*5.0)+.002*Math.cos(angle*2.0) : 0;
                double[] at=new double[3],nn=new double[3];
                for(int d=0;d<3;d++) {
                    double q=radial[d]*Math.cos(angle)+other[d]*Math.sin(angle);
                    at[d]=p[d]+q*radius+jag*tangent[d];
                    nn[d]=q+slope*tangent[d]+(.14-.11*u)*Math.cos(6*angle+8*u)
                        *(radial[d]*Math.sin(angle)-other[d]*Math.cos(angle));
                }
                double t=start+(broken?.5-start:1-start)*u;
                ids[i][j]=mesh.vert(at,unit(nn[0],nn[1],nn[2]),(333+398*v)/ATLAS,(6+497*t)/ATLAS);
                if(i==0 || j==0) continue;
                mesh.tris.add(new int[]{ids[i-1][j-1],ids[i-1][j],ids[i][j]});
                mesh.tris.add(new int[]{ids[i-1][j-1],ids[i][j],ids[i][j-1]});
            }
        }
        for(int j=0;j<sides;j++) {
            double[] a=mesh.verts.get(ids[n][j]),b=mesh.verts.get(ids[n][j+1]);
            double[] uv={.95,.41};
            mesh.tri(path[n],a,b,uv,uv,uv);
        }
    }
}

