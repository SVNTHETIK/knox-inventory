import java.awt.BasicStroke;
import java.awt.Color;
import java.awt.Font;
import java.awt.GradientPaint;
import java.awt.Graphics2D;
import java.awt.RenderingHints;
import java.awt.geom.Path2D;
import java.awt.image.BufferedImage;
import java.io.IOException;
import java.util.Random;

/** Under the flag (author, 2026-12-13). Three stranded travellers, one tin between
 *  them. The torn box, bent metal, rough joinery and textiles share a single draw. */
final class BarRations extends MenuGen {
    final Mesh m = new Mesh();
    final Random rnd = new Random(9327);
    static final double[] PLAID = barCell(4,4,504,504);
    static final double[] RAG = barCell(516,4,504,504);
    static final double[] DUST = barCell(1028,4,504,504);
    static final double[] CARD = barCell(1540,4,502,504);
    static final double[] STAMP = barCell(517,772,502,248);
    static final double[] STEEL = barCell(1031,518,495,244);
    static final double[] RUST = barCell(1031,773,495,243);
    static final double[] FRUIT = barCell(1541,518,502,244);
    static final double[] CORN = barCell(1541,773,502,244);
    static final double[] DARK = barCell(1040,786,20,20);
    static final double FLOOR = .005;

    static void build() throws IOException {
        BarRations r = new BarRations();
        atlas();
        r.props();
        barFinish(r.m,"bar_supplies");
    }

    void props() {
        crate(Xf.move(-.65,FLOOR,-.43).mul(Xf.rotY(9)));
        carton(Xf.move(.19,FLOOR,-.17).mul(Xf.rotY(-13)));
        blanket(Xf.move(.995,FLOOR,-.306).mul(Xf.rotY(-6)));
        can(Xf.move(.10,FLOOR,-.733).mul(Xf.rotY(47)), false, true);
        can(Xf.move(.39,.051,-.648).mul(Xf.rotY(-18)).mul(Xf.rotZ(90)).mul(Xf.rotY(176)), false, false);
    }

    // The top half of the sheet has all the UVs. Mirror as for the other
    // props: the game can change the STB flip flag while the room loads.
    static void atlas() throws IOException {
        BufferedImage im = new BufferedImage(2048,2048,BufferedImage.TYPE_INT_RGB);
        for (int j = 0; j < 512; j++) for (int i = 0; i < 512; i++) {
            double grain = hash(i,j,528) - .5;
            double soil = fbm(i/75., j/69., 32, 773, 4);
            double worn = fbm(i/14., j/24., 64, 331, 3);
            double weave = ((i+j)%5<2 ? .89 : 1.05) * (.81 + .29*worn + .21*grain);
            double dye = check(i) + check(j);
            double trace = i%96 < 2 || j%96 < 2 ? .36 : 0;
            double p = (.72+.36*soil) * weave;
            pixel(im,i,j,(44+48*dye+180*trace)*p,(44+9*dye+130*trace)*p,(49+4*dye+85*trace)*p);
            double stain = .48 + .52 * smooth(.17,.57,soil*.71 + worn*.29);
            double towel = weave * stain;
            int dx = Math.min(i,511-i);
            if (dx >= 24 && dx <= 31 || dx >= 41 && dx <= 46) pixel(im,i+512,j,61*towel,92*towel,91*towel);
            else pixel(im,i+512,j,187*towel,173*towel,135*towel);
            // Five by three pale rings in the dust where tins stood. The
            // sunken edge and corner dirt stay inside the box as it twists.
            double u = (i-4.)/504, v = (j-4.)/504;
            double d = Math.hypot((u*5)%1 - .5, (v*3)%1 - .5) + .022 * grain;
            double k = .74 + .28*soil + grain*.14 + .09*worn;
            double edge = Math.min(Math.min(u,1-u),Math.min(v,1-v));
            double dust = k*(.54+.46*smooth(0,.15,edge)) * (1.0 - (.45+.64*soil)*
                (.17*smooth(.472,.436,d) + .25*smooth(.043,.008,Math.abs(d-.405))));
            pixel(im,i+1024,j,153*dust,124*dust,86*dust);
            k *= .75+.25*smooth(.17,.55,soil) + (i%7 < 2 ? .03 : 0) - .14*smooth(420,511,j);
            pixel(im,i+1536,j,151*k,111*k,72*k);
            if (j%2 == 0) pixel(im,i+512,j/2+768,167*k,129*k,84*k);

            if (j < 256) {
                for (int strip = 0; strip < 3; strip++) {
                    int x = i + strip*512;
                    double cross = j + 23*vnoise(x/233.,j/104.,16,579) + 2*vnoise(x/28.,j/22.,64,665);
                    double knots = Math.hypot((x%341-180)/89.,(j%173-86)/19.);
                    cross += 15*Math.exp(-knots*knots);
                    double wood = .63 + .43*fbm(x/89.,cross/3.2,128,337,4)
                        + .31*fbm(x/259.,cross/53,128,450,3) + .09*grain - .09*Math.cos(cross*1.35);
                    wood *= 1 - .24*Math.exp(-knots*knots);
                    double b = strip == 2 ? .67 : 1;
                    pixel(im,x%1024,j+512+(strip==2?256:0),149*b*wood,111*b*wood,73*b*wood);
                }
                double metal = 126 + 76*fbm(i/45.,j/3.,256,331,3) + 19*grain + 26*Math.sin(i*.041);
                double rust = smooth(.62,.27,.54*soil+.46*worn);
                pixel(im,1024+i,512+j,metal*1.07,metal*1.02,metal*.954);
                pixel(im,1024+i,768+j,metal*.68,metal*(.69-.39*rust),metal*(.63-.48*rust));
            }
        }
        Graphics2D g = im.createGraphics();
        g.setRenderingHint(RenderingHints.KEY_ANTIALIASING,RenderingHints.VALUE_ANTIALIAS_ON);
        g.setColor(new Color(42,33,26));
        g.fillRect(1031,778,40,40);
        labels(g,true);
        labels(g,false);
        g.translate(512,768);
        g.setColor(new Color(87,49,32,220));
        g.setFont(new Font("SansSerif",Font.BOLD,37));
        centred(g,"ORCHARD VALLEY",256,74);
        g.fillRect(55,88,402,4);
        g.setFont(new Font("SansSerif",Font.BOLD,24));
        centred(g,"FREESTONE PEACHES",256,130);
        g.setFont(new Font("Monospaced",Font.BOLD,21));
        centred(g,"15  /  29 OZ      LOT 621",256,166);
        g.setFont(new Font("Monospaced",Font.PLAIN,17));
        centred(g,"PACKED IN GEORGIA     U.S.A.",256,206);
        g.translate(-512,-768);
        Random age = new Random(1228);
        for (int i = 0; i < 6200; i++) {
            int x = age.nextInt(2048), y = age.nextInt(512)+512;
            int n = 1+age.nextInt(x < 1024 && y < 768 ? 84 : 9);
            g.setColor(age.nextBoolean() ? new Color(51,35,20,52) : new Color(229,212,176,53));
            g.drawLine(x,y,x+n,y+age.nextInt(3)-1);
        }
        g.dispose();
        for (int y = 0; y < 1024; y++) for (int x = 0; x < 2048; x++)
            im.setRGB(x,2047-y,im.getRGB(x,y));
        save(im,"textures/knoxmenu/bar_rations.png");
    }

    static double check(int i) {
        int k = i % 96;
        return k < 39 ? .88 : k < 52 || k >= 68 && k < 74 ? .44 : 0;
    }

    static void pixel(BufferedImage im,int x,int y,double r,double g,double b) {
        im.setRGB(x,y,(int)Math.min(255,r)<<16 | (int)Math.min(255,g)<<8 | (int)Math.min(255,b));
    }

    // Paper labels wrap once around each can. The front is at u=.5.
    static void labels(Graphics2D g,boolean peaches) {
        g.translate(1536,peaches ? 512 : 768);
        Color cream = new Color(237,213,151), ink = new Color(67,36,26);
        Color brand = peaches ? new Color(137,44,31) : new Color(57,86,59);
        g.setColor(cream);
        g.fillRect(0,0,512,256);
        g.setColor(brand);
        g.fillRect(0,8,512,58);
        g.fillRect(0,208,512,39);
        g.fillRect(0,71,512,3);
        g.fillRect(0,201,512,3);
        g.setColor(cream);
        g.setFont(new Font("Serif",Font.BOLD,23));
        centred(g,"ORCHARD VALLEY",256,47);
        g.setFont(new Font("SansSerif",Font.BOLD,16));
        centred(g,peaches ? "HALVES IN HEAVY SYRUP" : "WHOLE KERNEL",256,233);
        g.setColor(ink);
        g.setFont(new Font("Serif",Font.BOLD,35));
        centred(g,peaches ? "PEACHES" : "CORN",256,113);
        if (peaches) {
            for (int i = 0; i < 3; i++) {
                int x = 187+49*i;
                g.setColor(new Color(54,91,37));
                g.fillOval(x-25,124,56,17);
                g.setPaint(new GradientPaint(x,132,new Color(246,175,54),x+27,179,new Color(176,63,22)));
                g.fillOval(x,123-4*i,67,68);
                g.setColor(new Color(133,65,21));
                g.drawArc(x+4,127-i*4,32,53,-69,130);
            }
        } else {
            g.setColor(new Color(73,116,54));
            g.fillOval(159,132,203,53);
            g.setColor(new Color(224,167,43));
            for (int j=0;j<4;j++) for(int i=0;i<13;i++) g.fillOval(183+i*11,127+12*j,10,12);
        }
        g.setColor(ink);
        g.setFont(new Font("SansSerif",Font.BOLD,11));
        g.drawString("INGREDIENTS",15,95);
        g.setFont(new Font("SansSerif",Font.PLAIN,10));
        g.drawString(peaches ? "Peaches, sugar," : "Corn, water,",15,112);
        g.drawString(peaches ? "water, corn syrup" : "salt, sugar",15,126);
        g.drawString("PRODUCT OF USA",15,155);
        g.drawString("NET WT 29 OZ",15,179);
        Random r = new Random(3475);
        for (int i=404;i<493;i+=3) g.fillRect(i,98,r.nextBoolean()?1:2,59);
        g.drawString("0 42761 76541 2",405,173);
        g.translate(-1536,peaches ? -512 : -768);
    }

    double[] timber(int h) {
        return barCell(9+rnd.nextInt(105),520+rnd.nextInt(238-h),842+rnd.nextInt(59),h);
    }

    void batten(Xf at,double w,double h,double d,double x,double y,double z) {
        m.box(w,h,d,at.mul(Xf.move(x,y,z)),timber(110),barCell(12,786,480,177));
    }

    // The crate has been turned onto its long side as a low table. A board
    // was wrenched out of the near face. The broken ends are splintered in 3D.
    void crate(Xf at) {
        for (int i=0; i<4; i++) {
            double z = (i-1.5)*.128;
            double[] wood = timber(155);
            m.box(.84,.018,.125,at.mul(Xf.move(0,.481,z)),wood,wood);
            batten(at,.84,.017,.125,0,.009,z);
            batten(at,.84,.108,.014,0,.068+i*.114,-.244);
            for (int sign : new int[]{-1,1}) {
                Xf side = at.mul(Xf.move(.412*sign,0,0)).mul(Xf.rotY(sign*90));
                batten(side,.478,.104,.015,0,.068+.114*i,0);
                for (int end : new int[]{-1,1}) {
                    barLathe(m,7,new double[][] {{0,.0048},{.0012,.0038}},
                        at.mul(Xf.move(sign*.379,.49,z+.039*end)),RUST,true,false);
                }
            }
        }
        for (int s : new int[]{-1,1}) {
            for (int e : new int[]{-1,1}) {
                batten(at.mul(Xf.move(.381*s,.245,.21*e)).mul(Xf.rotZ(90)),.46,.045,.045,0,0,0);
            }
            splinter(at.mul(Xf.move(-s*.419,.214,.245)).mul(Xf.rotZ(s==1?0:180)), s==1 ? .18 : .23);
            for (double y : new double[]{.061,.127,.188,.243,.41,.449})
                barLathe(m,7,new double[][] {{0,.0057},{.002,.0046}},
                    at.mul(Xf.move(s*.384,y,.256)).mul(Xf.rotX(90)),RUST,true,false);
        }
        batten(at,.84,.121,.022,0,.087,.245);
        batten(at,.84,.101,.022,0,.413,.245);
        batten(at.mul(Xf.move(.08,.099,.147)).mul(Xf.rotZ(8)).mul(Xf.rotY(-11)),.52,.092,.012,0,0,0);
        setTube(m,at,new double[][] {{.344,.384,.253},{.338,.38,.275},{.345,.369,.298}},.0023,RUST);
        // The last unopened tin. Cloth is flat under it, a frayed end over the edge.
        rag(at.mul(Xf.move(-.111,.49,.038)));
        can(at.mul(Xf.move(-.072,.495,.033)).mul(Xf.rotY(15)),true,true);
        spoon(at.mul(Xf.move(.112,.49,.094)).mul(Xf.rotY(-9)),1.0,STEEL);
        spoon(at.mul(Xf.move(.187,.49,.051)).mul(Xf.rotY(4)),.84,RUST);
        spoon(at.mul(Xf.move(.289,.49,.109)).mul(Xf.rotY(12)),1.08,STEEL);
    }

    void splinter(Xf at,double length) {
        double[] end = {0,.009,-.038,.052,-.007,.014,-.008,.043,-.021,.001};
        for (int i=0; i<end.length-1; i++) {
            double y = (i-4.5)*.012, y1=y+.012;
            double x=length+end[i], x1=length+end[i+1];
            double[] uv=barCell(152,569+i*12,313,13);
            for (int s : new int[]{-1,1}) {
                double z=.011*s;
                m.quad(at.point(0,y,z),at.point(x,y,z),at.point(x1,y1,z),at.point(0,y1,z),uv);
            }
            m.quad(at.point(x,y,.011),at.point(x,y,-.011),at.point(x1,y1,-.011),at.point(x1,y1,.011),timber(56));
        }
        for (int s : new int[]{-1,1}) {
            double y=.054*s;
            m.quad(at.point(0,y,.011),at.point(length,y,.011),at.point(length,y,-.011),at.point(0,y,-.011),timber(68));
        }
    }

    // Stamped bowls and tapering handles, in three mismatched sizes.
    void spoon(Xf at,double scale,double[] metal) {
        at=at.mul(Xf.scale(scale,scale,scale));
        setStrap(m,at,new double[][] {{0,.002,.07},{0,.0016,.063},{0,.0016,.043},{0,.004,.008},
            {0,.011,-.051},{0,.01,-.066}},new double[]{.009,.017,.015,.008,.006,.008},.002,metal);
        Xf bowl = at.mul(Xf.move(0,.001,-.095)).mul(Xf.scale(.74,1,1));
        barLathe(m,14,new double[][] {{0,.007},{.002,.015},{.009,.03},{.0103,.03},
            {.003,.015},{.0012,.007}},bowl,metal,true,true);
    }

    // Sample a drape at its material coordinates and share the grid vertices,
    // so a wrinkle is smooth even where its diagonal turns in the light.
    interface Fabric { double[] point(double u, double v); }

    void cloth(Xf at,int nx,int ny,Fabric surface,double[] tex) {
        int base=m.verts.size();
        for (int j=0; j<=ny; j++) for (int i=0; i<=nx; i++) {
            double u=(double)i/nx,v=(double)j/ny;
            double[] p=surface.point(u,v), a=surface.point(u+.003,v), b=surface.point(u,v+.003);
            double[] n=Mesh.normal(p,b,a);
            m.vert(at.point(p[0],p[1],p[2]),dirOf(at,at.point(0,0,0),n[0],n[1],n[2]),
                tex[0]+u*(tex[2]-tex[0]),tex[3]+v*(tex[1]-tex[3]));
            if (i*j>0) {
                int k=base+j*(nx+1)+i;
                m.tris.add(new int[]{k-nx-2,k-1,k});
                m.tris.add(new int[]{k-nx-2,k,k-nx-1});
            }
        }
    }

    void rag(Xf at) {
        Fabric cloth=(u,v)->{
            double x=(u-.5)*.304 + .018*Math.sin(v*6);
            double a=v*.606-.387;
            double wave = Math.sin(24*u+2*v)+.55*Math.cos(44*u-v);
            double fall = smooth(0,.17,a);
            double z=.217+Math.min(0,a) + smooth(-.019,.021,a)*(.018 + .02*fall) + wave*.011*fall;
            double y=.004-Math.max(0,a) + .0018*wave*smooth(.068,.13,Math.abs(x-.036)) +
                fall*(.014*Math.cos(u*6)+.019*(u-.5));
            return new double[]{x,y,z};
        };
        cloth(at,27,24,cloth,RAG);
        for (int i=0;i<32;i++) {
            double[] start=cloth.point(.01+i*.031,1);
            double[] end={start[0]+.006*rnd.nextDouble(),start[1]-.017*rnd.nextDouble(),start[2]+.007*rnd.nextDouble()};
            barLimb(m,at,start,end,.0009,.00045,RAG);
        }
    }

    // A wet plaid blanket pushed against the wall, frayed at the hem. A
    // corner folds back over itself and the edge collapses onto the boards.
    void blanket(Xf at) {
        Fabric cloth=(u,v)->{
            double a=u*2-1, b=v*2-1;
            double d=.5+.5*Math.cos(Math.PI*Math.min(1,Math.max(Math.abs(a),Math.abs(b))));
            double x=a*(.38+.058*Math.sin(v*6))+.065*b+.022*Math.sin(v*15+u);
            double roll=smooth(.74,.97,v)*(.25+.04*Math.sin(a*7));
            double z=b*.527+.024*Math.sin(13*u+v)+.037*Math.sin(23*u-v)*b-roll;
            double fold=.045*Math.sin(u*19-v*6)+.024*Math.sin(u*36+v*15)+.025*Math.cos(u*9-v*23);
            double crest=Math.exp(-Math.pow((u-.39-.11*Math.sin(5*v))/.105,2));
            double lift=Math.exp(-Math.pow((v-.812)/.13,2)) * .13;
            double y=.001+d*(.089+fold+.041*crest)+lift*(.5+.25*Math.sin(a*5)+.14*Math.sin(a*16));
            y+=smooth(.76,.985,v)*(.035+.021*Math.sin(21*u))+d*.016*Math.sin(u*55-v*34);
            y *= .86*smooth(0,.12,1-Math.abs(a));
            return new double[]{x,Math.max(.0005,y),z};
        };
        cloth(at,52,43,cloth,PLAID);
        for (int i=0;i<38;i++) {
            double[] f=cloth.point((i+.5)/38,1);
            barLimb(m,at,f,new double[] {f[0]+.007*rnd.nextDouble(),Math.max(0,f[1]-.012*rnd.nextDouble()),
                f[2]-.031*rnd.nextDouble()},.0017,.0007,PLAID);
        }
    }

    // Corrugated board. All four faces tilt differently. A kink in the long
    // side runs through its flap. The cover has been ripped along the seam.
    void carton(Xf at) {
        m.box(.499,.006,.299,at.mul(Xf.move(0,.003,0)), CARD,CARD);
        barFlat(m,at,.495,.295,0,.0065,0,0,DUST);
        for (int face=0; face<4; face++) {
            double w=face%2==0?.50:.30, d=face%2==0?.15:.25;
            Xf side=at.mul(Xf.rotY(90*face));
            int n=18;
            double[][][] profile=new double[n+1][][];
            for (int i=0;i<=n;i++) {
                double t=(double)i/n, x=(t-.5)*w;
                double bow=Math.sin(t*Math.PI);
                double dip=bow*(.031+.072*Math.exp(-Math.pow((t-.34)/.18,2)));
                double tear=face==0 && i<6 ? .018*(i%3)+.014 : 0;
                double h=.225-dip*(face==0 ? 1:face==1?.7:.23);
                double lean=.037*bow*Math.sin(5*t+face);
                double angle=new double[]{.73,.26,-.53,.61}[face];
                double ext=.14-tear-.011*rnd.nextDouble();
                double reach=d+lean+ext*Math.cos(angle);
                profile[i]=new double[][] {
                    {x,0,d},{x,h*.57,d+lean*.42},{x,h,d+lean},
                    {x,h-ext*Math.sin(angle)*.48,d+lean+ext*Math.cos(angle)*.54},
                    {x,h-ext*Math.sin(angle)+.016*Math.sin(6*t+face),reach}
                };
            }
            for(int i=1;i<=n;i++) for (int j=1;j<=4;j++) {
                double[][] a=profile[i-1],b=profile[i];
                double[] uv=face==0 && j>2?STAMP:CARD;
                double v0=j%2==1?uv[1]:(uv[1]+uv[3])*.5;
                double v1=j%2==1?(uv[1]+uv[3])*.5:uv[3];
                double du=(uv[2]-uv[0])/n;
                m.quad(point(side,a[j-1]),point(side,b[j-1]),point(side,b[j]),point(side,a[j]),
                    j<=2 ? new double[]{uv[0]+(i-1)*du,v0,uv[0]+i*du,v1} :
                    new double[]{uv[0]+(i-1)*du,uv[1]+uv[3]-v0,uv[0]+i*du,uv[1]+uv[3]-v1});
                if (j==4) {
                    double[] p=a[4],q=b[4];
                    m.quad(point(side,p),point(side,q),side.point(q[0],q[1]-.004,q[2]),side.point(p[0],p[1]-.004,p[2]),DARK);
                }
            }
        }
    }

    static double[] point(Xf at,double[] p) {
        return at.point(p[0],p[1],p[2]);
    }

    // A real rim, dents, recessed ends, torn paper and a bent-back lid. One
    // almost intact label, one sliver on the already emptied tins.
    void can(Xf at,boolean closed,boolean peaches) {
        int n=closed?28:20;
        double h=.124;
        double[] steel=closed?STEEL:RUST;
        double[] label=peaches?FRUIT:CORN;
        double[] seam={0,.003,.006,.022,.03,.046,.062,.088,.096,.117,.121,.124};
        for (int i=0;i<n;i++) {
            for (int j=1;j<seam.length;j++) {
                double u0=(double)i/n,u1=(double)(i+1)/n;
                double y0=seam[j-1],y1=seam[j];
                boolean printed=j>=3 && j<=9 && (closed || i<7 || i>n-6 || j<3+(i*7)%4);
                double[] tex=printed?label:steel;
                double lo=printed?.006:0,span=printed?.111:h;
                double v0=(y0-lo)/span, v1=(y1-lo)/span;
                double[] uv={lerp(tex[0],tex[2],u0),lerp(tex[1],tex[3],v0),lerp(tex[0],tex[2],u1),lerp(tex[1],tex[3],v1)};
                m.quad(wall(at,u0,y0,closed),wall(at,u1,y0,closed),wall(at,u1,y1,closed),wall(at,u0,y1,closed),uv);
            }
        }
        if (!closed) {
            Xf inside=at.mul(Xf.scale(.964,1,.964));
            for (int i=0;i<n;i++) for (int j=1;j<seam.length;j++) {
                double u0=(double)i/n,u1=(double)(i+1)/n;
                double y0=seam[j-1],y1=seam[j];
                m.quad(wall(inside,u0,y0,false),wall(inside,u1,y0,false),
                    wall(inside,u1,y1,false),wall(inside,u0,y1,false),
                    new double[]{lerp(RUST[0],RUST[2],u0),lerp(RUST[1],RUST[3],y0/h),
                        lerp(RUST[0],RUST[2],u1),lerp(RUST[1],RUST[3],y1/h)});
            }
        }
        barLathe(m,n,new double[][] {{0,.046},{.0024,.046},{.0038,.044}},at,steel,true,true);
        barLathe(m,n,new double[][] {{h-.0038,.044},{h-.003,.046},{h,.046},{h,.042},
            {h-.004,.042}},at,steel,false,false);
        if (closed) {
            // Concentric pressed rings on the unbroken lid.
            barLathe(m,n,new double[][] {{.120,.042},{.122,.039},{.122,.036},{.120,.034},
                {.120,.029},{.1218,.027},{.120,.025},{.120,.021},{.121,.019}},
                at,STEEL,true,false);
        } else {
            // Jagged lip, a dark stain at the bottom, one torn flap left in
            // the hinge. The other lid came clean off.
            barLathe(m,n,new double[][] {{.003,.042},{.004,.041}},at,DARK,true,false);
            if (peaches) {
                Xf hinge=at.mul(Xf.move(0,h,-.041)).mul(Xf.rotX(-105)).mul(Xf.move(0,0,.039));
                barLathe(m,n,new double[][] {{0,.041},{.001,.041},{.003,.037},{.001,.033}},
                    hinge,RUST,true,true);
            }
            for(int i=0;i<16;i++) {
                Xf edge=at.mul(Xf.rotY(i*22.5));
                m.tri(edge.point(0,h,.042),edge.point(.0157,h,.0388),
                    edge.point(.007,h+.006*(rnd.nextDouble()-.5),.034+.005*rnd.nextDouble()),
                    new double[]{.55,.27},new double[]{.58,.27},new double[]{.565,.3});
            }
            for (int i=0;i<5;i++) {
                double y=.02+i*.015;
                double u=7./n;
                double[] a=wall(at,u,y,false), b=wall(at,u,y+.015,false);
                double[] c=at.point(-.056-.014*Math.sin(i),y+.011,.041);
                double[] d=at.point(-.056-.014*Math.sin(i+1),y+.026,.041);
                m.quad(a,c,d,b,new double[]{label[0],lerp(label[1],label[3],y/h),label[0]+.043,
                    lerp(label[1],label[3],(y+.015)/h)});
            }
        }
    }

    static double[] wall(Xf at,double u,double y,boolean closed) {
        double a=2*Math.PI*(u-.5);
        double r=.044;
        if (!closed) {
            double k=Math.sin(Math.PI*y/.124);
            r-=k*(.0016*Math.sin(4*a+28*y)+.018*Math.exp(-Math.pow((a+.18-6*y)/.64,2)));
        }
        return at.point(r*Math.sin(a),y,r*Math.cos(a));
    }
}
