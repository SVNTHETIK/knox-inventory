import java.io.IOException;
import java.util.Random;

/** What was here before this winter. Author, 13 Dec 2026. */
final class BarRelics extends MenuGen {
    static void build() throws IOException {
        Mesh oak = new Mesh(), prints = new Mesh();
        // Keep the full resolution of the original contact sheet in bar_album.png.
        // Fine brass returns, discoloured mats and bent nails belong to the wood atlas.
        print(oak, prints, Xf.move(-3.55,2.3,.001).mul(Xf.rotZ(1.2)), .56, .42, 0, M_DARK);
        print(oak, prints, Xf.move(-3.00,2.27,.002).mul(Xf.rotZ(-4.2)), .435, .326, 1, M_COAL);
        print(oak, prints, Xf.move(-3.32,1.8,.001).mul(Xf.rotZ(-6.7)), .52, .39, 2, M_VARNISH);
        // A loose snapshot pushed into the corner of the team picture.
        Xf loose = Xf.move(-3.098,1.645,.047).mul(Xf.rotZ(11)).mul(Xf.rotX(-9));
        barSheet(oak,loose,.173,.139,0,0,0,0,barMat(M_PAPER));
        barSheet(prints,loose,.161,.119,0,.003,.0015,0,cell(3));
        barLathe(oak,10,new double[][] {{0,.003},{.04,.003},{.043,.005}},loose.mul(Xf.move(-.046,.058,-.04)).mul(Xf.rotX(90)),barMat(M_BRASS),true,false);
        // The frame model stands on the wall at -7.97. Move only the prints here so
        // the dog's other print can share one draw call over on the side wall.
        barSheet(prints,Xf.move(5.985,1.7511,2.09148+7.97).mul(Xf.rotY(-90)).mul(Xf.rotZ(3)),.357,.277,0,0,0,0,cell(3));
        barFinish(oak,"bar_frames");
        barFinish(prints,"bar_album");
        barWallThings("bar_wall_things");
        stool();
        supper();
    }

    static double[] cell(int slot) {
        double x = .5 * (slot & 1), y = .5 * (slot >> 1);
        return new double[]{x+.006,y+.494,x+.494,y+.006};
    }

    static void print(Mesh m, Mesh paper, Xf at, double w, double h, int slot, int timber) {
        barBox(m,at,w,h,.015,0,0,.008,M_PAPER);
        barSheet(paper,at,w-.023,h-.023,0,0,.0165,0,cell(slot));
        for (int i=0;i<4;i++) {
            Xf trim = at.mul(Xf.rotZ(i*90));
            double a = i%2==0?w:h, b=(i%2==0?h:w)*.5;
            barBox(m,trim,a+.037,.019,.027,0,b+.009,.014,timber);
            barBox(m,trim,a+.003,.0035,.004,0,b+.001,.026,M_BRASS);
            barBox(m,trim,a+.033,.005,.006,0,b+.016,.027,M_BARK);
            barBox(m,trim,.005,.009,.0009,a*.5+.009,b+.01,.031,M_BRASS);
        }
        // Split lower moulding and a hairline across the corner of the glass.
        if (slot==2) {
            Xf crack=at.mul(Xf.move(-.248,.064,.017));
            double[][] path={{0,0,0},{.041,.014,0},{.052,.012,0},{.099,.055,0},{.107,.098,0},{.151,.12,0}};
            for(int i=1;i<path.length;i++)
                barLimb(m,crack,path[i-1],path[i],.0012,.00065,barMat(M_TIN));
            barBox(m,at.mul(Xf.move(-.2,-h*.5-.016,.029)).mul(Xf.rotZ(7)),.097,.005,.009,0,0,0,M_CUT);
        }
    }

    static void stool() throws IOException {
        Mesh m = new Mesh();
        Xf at = Xf.id();
        barLathe(m,40,new double[][]{{.782,.144},{.791,.168},{.8,.18},{.805,.183},{.829,.183},{.837,.178},{.84,.165}},
            at,barMat(M_VARNISH),true,true);
        barLathe(m,40,new double[][]{{.803,.184},{.808,.184}},at,barMat(M_DARK),false,false);
        for(int i=0;i<4;i++) {
            Xf corner=at.mul(Xf.rotY(i*90+45)).mul(Xf.move(.24,0,0)).mul(Xf.rotZ(6.2));
            barLathe(m,12,new double[][] {{.002,.021},{.028,.024},{.052,.02},{.191,.016},{.204,.023},{.218,.023},
                {.226,.018},{.282,.021},{.305,.025},{.324,.02},{.4,.022},{.474,.018},{.5,.024},
                {.524,.018},{.601,.021},{.642,.017},{.666,.026},{.8,.025}},corner,barMat(M_BARK),true,true);
            barLathe(m,12,new double[][]{{.002,.022},{.019,.025}},corner,barMat(M_IRON),false,false);
            Xf brace=at.mul(Xf.rotY(i*90));
            barLimb(m,brace,new double[]{-.148,.301,.148},new double[]{.148,.301,.148},.013,.013,barMat(M_DARK));
            barBox(m,brace,.229,.064,.022,0,.748,.115,M_DARK);
        }
        for(double z: new double[]{-.073,.058}) barBox(m,at,.285,.0008,.0016,0,.8401,z,M_DARK);
        barFinish(m,"bar_stool");
    }

    static void supper() throws IOException {
        Mesh m = new Mesh();
        Xf at = Xf.id();
        Random r = new Random(81593);
        barBox(m,at,1.12,.009,.75,0,.006,0,M_RUST);
        barLathe(m,36,new double[][]{{.011,.353},{.019,.32},{.026,.08}},at,barMat(M_COAL),true,false);
        for(int i=0;i<130;i++) {
            double a=r.nextDouble()*6.28, d=.13+.33*r.nextDouble();
            Xf ember=Xf.move(Math.cos(a)*d,.018,Math.sin(a)*d*.76).mul(Xf.rotY(r.nextDouble()*360)).mul(Xf.rotX(12));
            barBox(m,ember,.009+.06*r.nextDouble(),.004+.015*r.nextDouble(),.01+.017*r.nextDouble(),0,.005,0,
                i%7==0?M_TIN:i%3==0?M_ASH:M_COAL);
        }
        for(int i=0;i<3;i++) {
            Xf brick=at.mul(Xf.rotY(120*i+35));
            barBox(m,brick,.207,.061,.092,0,.045,.145,M_BRICK);
            barBox(m,brick,.204,.004,.046,0,.076,.124,M_COAL);
        }
        // A soot-blackened enamel pot, empty but for a frozen skin of water at the bottom.
        Xf pot=Xf.move(.002,.078,-.007).mul(Xf.rotY(-23));
        barLathe(m,36,new double[][]{{0,.117},{.01,.134},{.03,.14},{.158,.148},{.17,.145}},pot,barMat(M_IRON),false,true);
        barLathe(m,36,new double[][]{{.074,.146},{.157,.15}},pot,barMat(M_JACKET),false,false);
        barLathe(m,36,new double[][]{{.157,.15},{.166,.152},{.17,.149},{.17,.142},{.163,.14},{.015,.13}},
            pot,barMat(M_TIN),false,false);
        barLathe(m,32,new double[][]{{.015,.13},{.022,.131}},pot,barMat(M_STEEL),true,false);
        for(int s:new int[]{-1,1}) {
            double[][] wire={{.137*s,.113,-.043},{.183*s,.133,-.038},{.193*s,.137,0},{.183*s,.133,.038},{.137*s,.113,.043}};
            for(int i=1;i<wire.length;i++) barLimb(m,pot,wire[i-1],wire[i],.007,.007,barMat(M_IRON));
        }
        Xf lid=Xf.move(.362,.011,.14).mul(Xf.rotY(27));
        barLathe(m,36,new double[][]{{0,.151},{.009,.152},{.018,.14},{.036,.1},{.042,.028}},lid,barMat(M_JACKET),true,false);
        barLathe(m,16,new double[][]{{.04,.014},{.056,.017},{.062,.026},{.072,.022}},lid,barMat(M_BAKELITE),true,false);
        barFinish(m,"bar_fire");
    }
}
