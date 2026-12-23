import java.awt.BasicStroke;
import java.awt.Color;
import java.awt.Font;
import java.awt.Graphics2D;
import java.awt.RenderingHints;
import java.awt.geom.Path2D;
import java.awt.image.BufferedImage;
import java.io.IOException;
import java.util.Random;

/** Both faces of the winter bar, seen on foot (the author, 2026-12-13).
 *  Keep the original counter in place: the hero, the radio, the journal and
 *  the plush have their own animations on its top. Coordinates in metres. */
final class BarService extends MenuGen {
    static final double BAY = 0.875;
    static final Xf FRONT = Xf.move(0.2, 0, 0.58).mul(Xf.rotY(180));
    static final Xf WORK = Xf.move(0.2, 0, 1.08);
    static final String[][] KEYS = {
        {"C","CA","NO","RTN","0","00",".","TAX","ST",""},
        {"01","02","03","04","1","2","3","+","-","PAY"},
        {"05","06","07","08","4","5","6","%","X","CR"},
        {"09","10","11","12","7","8","9","PLU","ID","CHQ"},
        {"13","14","15","16","IN","OUT","RF","PO","T","CLK"}
    };

    final Mesh fittings = new Mesh(), joinery = new Mesh();
    final Random wear = new Random(7801);

    static void build() throws IOException {
        BarService bar = new BarService();
        texture();
        bar.front();
        bar.cabinets();
        bar.till(Xf.move(3.21, 1.103, 0.84).mul(Xf.rotY(-7)));
        barFinish(bar.fittings, "bar_service");
        barFinish(bar.joinery, "bar_service_art");
    }

    // The varnish has worn through to lighter timber on the edges. V stays
    // in the top half of the sheet, as in the bar's other pictures.
    static double[] patch(int x, int y, int w, int h) {
        return new double[] {x / 2048., (y + h) / 1024., (x + w) / 2048., y / 1024.};
    }

    static void texture() throws IOException {
        BufferedImage image = new BufferedImage(2048, 1024, BufferedImage.TYPE_INT_RGB);
        for (int y = 0; y < 512; y++) for (int x = 0; x < 1536; x++) {
            double a = x < 512 ? y : x, b = x < 512 ? x : y;
            double wave = 27 * fbm(a / 230, b / 110, 64, 403, 3);
            double s = b + wave + 3 * vnoise(a / 50, b / 35, 64, 719);
            double ring = Math.sin(s * 0.51 + 4 * fbm(a / 62, s / 22, 256, 902, 3));
            double fig = 0.55 + 0.36 * fbm(a / 200, s / 15, 128, 113, 3)
                + 0.38 * fbm(a / 68, s / 2.8, 512, 132, 3)
                - 0.18 * smooth(0.67, 1, ring) + 0.10 * hash(x, y, 397);
            int edge = Math.min(Math.min(x % 512, 511 - x % 512), Math.min(y, 511 - y));
            double raw = 0.25 * smooth(26, 4, edge) * vnoise(x / 8., y / 9., 256, 855);
            double damp = smooth(.44,.8,fbm(x*.014,y*.009,64,97,5)) * (.41+.59*smooth(0,512,y));
            double dust = 18 * smooth(.48,.74,fbm(x*.02,y*.02,64,83,4));
            double k = fig * (x < 512 ? 0.82 : x < 1024 ? 1 : 0.54) * (1-.76*damp);
            int r = (int) (113 * k + raw * 154 + dust), g = (int) (61 * k + raw * 120 + dust), b0 = (int) (32 * k + raw * 82 + dust);
            image.setRGB(x, y, r << 16 | g << 8 | b0);
        }
        Graphics2D g = image.createGraphics();
        g.setRenderingHint(RenderingHints.KEY_ANTIALIASING, RenderingHints.VALUE_ANTIALIAS_ON);
        g.translate(1024, 0);
        emblem(g);
        g.translate(512, 0);
        Random patina = new Random(1990);
        barWorn(g, patina, new int[] {0, 0, 512, 128}, new Color(186, 139, 66), 0.24);
        g.setColor(new Color(225, 209, 175));
        g.fillRect(0, 128, 512, 128);
        g.setFont(new Font("Monospaced", Font.BOLD, 18));
        g.setColor(new Color(71, 50, 39));
        String[] bill = {" 07/08/93   23:58", " CHECK  163   #04", "  2 x DRAFT   3.50", "   CASH      10.00", "   CHANGE     6.50"};
        for (int i = 0; i < bill.length; i++) g.drawString(bill[i], 4, 155 + 21 * i);
        g.setColor(new Color(64, 94, 89));
        g.fillRoundRect(230, 131, 277, 120, 21, 21);
        g.setColor(new Color(216, 205, 176));
        g.setFont(new Font("Serif", Font.ITALIC | Font.BOLD, 58));
        centred(g, "Glacier", 367, 191);
        g.setFont(new Font("SansSerif", Font.BOLD, 18));
        centred(g, "C O L D   S T O R A G E", 367, 225);
        g.setColor(new Color(54, 53, 50));
        g.fillRect(0, 256, 512, 96);
        g.setColor(new Color(196, 181, 154));
        g.setFont(new Font("SansSerif", Font.BOLD, 48));
        centred(g, "S U M M I T    820", 256, 321);
        for (int y = 352; y < 403; y++) for (int x = 0; x < 512; x++) {
            int v = (int) (15 * hash(x, y, 95)) - ((x + y) % 4 == 0 ? 17 : 0);
            int d = Math.min(x, 511 - x);
            int c = d >= 32 && d < 56 || d >= 64 && d < 72 ? 0x7d3028 : 0xb9ae8e;
            double grime = smooth(.37,.73,fbm(x/46.,y/7.,32,116,3));
            image.setRGB(x + 1536, y, c + v * 0x010101 - (int)(47*grime)*0x010101);
        }
        g.setFont(new Font("SansSerif", Font.BOLD, 14));
        for (int y = 0; y < 5; y++) for (int x = 0; x < 10; x++) {
            double[] color = BAR_MATS[keyColor(x,y)];
            g.setColor(new Color((float) color[0], (float) color[1], (float) color[2]));
            g.fillRect(x*51,406+y*21,51,21);
            g.setColor(x < 7 ? new Color(50,42,37) : new Color(224,215,192));
            centred(g,KEYS[y][x],x*51+25,422+y*21);
        }
        g.translate(-1536, 0);
        g.setStroke(new BasicStroke(1));
        for (int i = 0; i < 1100; i++) {
            int x = patina.nextInt(1536), y = patina.nextInt(512);
            int n = 1 + patina.nextInt(18);
            g.setColor(new Color(196, 151, 92, 12 + patina.nextInt(60)));
            g.drawLine(x, y, x + (x < 512 ? 1 : n), y + (x < 512 ? n : 1));
        }
        g.dispose();
        for (int y = 0; y < 512; y++) for (int x = 0; x < 2048; x++)
            image.setRGB(x, 1023 - y, image.getRGB(x, y));
        save(image, "textures/knoxmenu/bar_service_art.png");
    }

    // A leaping buck in a gilt roundel, the same distillery as the old mirror.
    static void emblem(Graphics2D g) {
        g.setColor(new Color(180, 130, 59));
        for (int inset : new int[] {30, 43, 107, 114}) {
            g.setStroke(new BasicStroke(inset == 43 ? 5 : 2));
            g.drawOval(inset, inset, 512 - 2 * inset, 512 - 2 * inset);
        }
        for (int side : new int[] {-1, 1}) {
            String s = side < 0 ? "COPPER BEND" : "KENTUCKY";
            g.setFont(new Font("Serif", Font.BOLD, side < 0 ? 45 : 34));
            for (int i = 0; i < s.length(); i++) {
                double a = -side * (i - (s.length() - 1) / 2.) * 0.203;
                g.rotate(a, 256, 256);
                centred(g, s.substring(i, i + 1), 256, side < 0 ? 91 : 449);
                g.rotate(-a, 256, 256);
            }
            int x = 256 + side * 182;
            g.fillPolygon(new int[] {x - 9, x, x + 9, x}, new int[] {256, 232, 256, 280}, 4);
        }
        Path2D p = new Path2D.Double();
        p.moveTo(163, 268);
        p.curveTo(195, 234, 237, 276, 288, 220);
        p.lineTo(299, 203); p.lineTo(283, 191); p.lineTo(305, 195);
        p.lineTo(319, 194); p.lineTo(348, 209); p.lineTo(344, 216);
        p.lineTo(314, 216); p.curveTo(310, 239, 300, 261, 282, 274);
        p.lineTo(325, 269); p.lineTo(361, 284); p.lineTo(365, 291);
        p.lineTo(321, 281); p.lineTo(283, 290); p.lineTo(308, 321);
        p.lineTo(296, 318); p.lineTo(258, 284);
        p.curveTo(222, 302, 209, 269, 199, 282);
        p.lineTo(185, 308); p.lineTo(161, 331); p.lineTo(154, 330);
        p.lineTo(174, 301); p.lineTo(147, 312); p.lineTo(143, 307);
        p.lineTo(165, 286); p.lineTo(146, 261); p.closePath();
        g.fill(p);
        g.setStroke(new BasicStroke(5, BasicStroke.CAP_ROUND, BasicStroke.JOIN_ROUND));
        g.drawPolyline(new int[] {308, 283, 255, 242, 242}, new int[] {198, 180, 175, 161, 147}, 5);
        g.drawPolyline(new int[] {300, 315, 310}, new int[] {192, 175, 158}, 3);
        g.drawLine(287, 180, 280, 156);
        g.drawLine(266, 176, 260, 153);
        g.setColor(new Color(52, 33, 22));
        g.fillOval(313, 201, 5, 5);
    }

    double[] grain(double w, double h) {
        int width = Math.min(496, (int) (640 * w)), height = Math.min(496, (int) (640 * h));
        int x = (w < h ? 0 : 512) + 8 + wear.nextInt(497 - width);
        int y = 8 + wear.nextInt(497 - height);
        double[] uv = patch(x, y, width, height);
        if (wear.nextBoolean()) return new double[] {uv[2], uv[3], uv[0], uv[1]};
        return uv;
    }

    void oak(Xf at, double w, double h, double d, double x, double y, double z) {
        joinery.box(w, h, d, at.mul(Xf.move(x, y, z)), grain(w, h), grain(Math.max(w, d), Math.min(h, d)));
    }

    // Mitred ogee around a field. In the local frame +z always points out.
    void moulding(Xf at, double w, double h, double bevel, double rise, double[] material) {
        for (int i = 0; i < 4; i++) {
            Xf side = at.mul(Xf.rotZ(i * 90));
            double a = 0.5 * (i % 2 == 0 ? w : h), b = 0.5 * (i % 2 == 0 ? h : w);
            joinery.quad(side.point(-a,-b,0), side.point(a,-b,0), side.point(a-bevel,-b+bevel,rise),
                side.point(-a+bevel,-b+bevel,rise), material);
        }
    }

    void field(Xf at, double w, double h, boolean medallion) {
        oak(at, w, h, 0.012, 0, 0, 0.004);
        moulding(at.mul(Xf.move(0,0,0.01)), w, h, 0.026, 0.015, grain(w, 0.026));
        moulding(at.mul(Xf.move(0,0,0.025)), w-0.052, h-0.052, 0.009, -0.003, patch(1548, 17, 472, 87));
        moulding(at.mul(Xf.move(0,0,0.022)), w-0.070, h-0.070, 0.018, -0.012, grain(w, 0.018));
        if (medallion) {
            barLathe(fittings,40,new double[][] {{0.01,0.306},{0.017,0.306},{0.023,0.297}},
                at.mul(Xf.rotX(90)),barMat(M_BRASS),false,false);
            roundel(at.mul(Xf.move(0,0,0.023)), 0.297, 40);
            for (int s : new int[] {-1,1}) {
                for (int t = -1; t <= 1; t++) {
                    barBox(fittings, at, t == 0 ? 0.295 : 0.208, 0.007, 0.004, 0.574*s, 0.033*t, 0.012, M_BRASS);
                }
                barBox(fittings, at.mul(Xf.move(0.574*s,0,0.015)).mul(Xf.rotZ(45)), 0.072, 0.072, 0.008, 0,0,0,M_BRASS);
            }
        }
    }

    void roundel(Xf at, double r, int sides) {
        for (int i = 0; i < sides; i++) {
            double a = i * Math.PI * 2 / sides, b = (i+1)*Math.PI * 2 / sides;
            double x = Math.cos(a), y = Math.sin(a), u = Math.cos(b), v = Math.sin(b);
            joinery.tri(at.point(0,0,0),at.point(x*r,y*r,0),at.point(u*r,v*r,0),
                new double[] {0.625,0.25},new double[] {0.625+0.12*x,0.25-0.24*y},new double[] {0.625+0.12*u,0.25-0.24*v});
        }
    }

    void front() {
        for (int i = 0; i <= 8; i++) {
            double x = BAY * (i-4);
            Xf post = FRONT.mul(Xf.move(x, 0, 0));
            if (i != 4) {
                oak(post, 0.103, 0.967, 0.066, 0, 0.516, 0.027);
                for (int j = -1; j <= 1; j++) oak(post, 0.014, 0.625, 0.013, j*0.026, 0.548, 0.065);
                for (double y : new double[] {0.171, 0.927}) {
                    oak(post, 0.132, 0.119, 0.081, 0, y, 0.032);
                    oak(post, 0.143, 0.019, 0.088, 0, y + 0.055, 0.037);
                    barBox(fittings, post, 0.134, 0.009, 0.083, 0, y - 0.046, 0.032, M_BRASS);
                }
            }
            if (i < 8 && i != 4) {
                double span = (i == 3 ? 2 : 1) * BAY;
                Xf cell = post.mul(Xf.move(span * 0.5, 0, 0));
                field(cell.mul(Xf.move(0, 0.546, 0)), span-0.155, 0.713, i == 3);
                oak(cell, span, 0.133, 0.083, 0, 0.067, 0.038);
                oak(cell, span, 0.096, 0.078, 0, 0.99, 0.038);
                oak(cell, span, 0.029, 0.093, 0, 0.942, 0.041);
            }
        }
        // Each end turns the corner under the top's overhang.
        for (int s : new int[] {-1,1}) {
            Xf end = Xf.move(0.2 + s*3.5, 0, 0.83).mul(Xf.rotY(s*90));
            field(end.mul(Xf.move(0,0.54,0)), 0.414, 0.753, false);
            oak(end, 0.525, 0.128, 0.062, 0, 0.067, 0.035);
            oak(end, 0.51, 0.07, 0.062, 0, 0.986, 0.035);
        }
        // Boot rail with bevelled sockets, floor stays and turned end caps.
        Xf rail = FRONT.mul(Xf.move(0, 0.193, 0.171));
        for (int i = -4; i < 4; i++) {
            barLathe(joinery, 12, new double[][] {{0,0.025}, {BAY,0.025}},
                rail.mul(Xf.move(BAY*i,0,0)).mul(Xf.rotZ(-90)), patch(1549,11,460,104), false,false);
        }
        for (int i = -4; i <= 4; i += 2) {
            Xf mount = rail.mul(Xf.move(BAY*i,0,0));
            barLathe(fittings, 10, new double[][] {{-0.188,0.044},{-0.18,0.044},{-0.17,0.018},{0,0.015}},
                mount, barMat(M_BRASS), false, true);
            barLathe(fittings, 10, new double[][] {{-0.102,0.043},{-0.091,0.043},{-0.081,0.018},{0,0.016}},
                mount.mul(Xf.rotX(90)), barMat(M_BRASS), false, false);
            Xf along = mount.mul(Xf.rotZ(i < 0 ? 90 : -90));
            barLathe(fittings, 12, new double[][] {{-0.027,0.027}, {-0.022,0.034},{0.022,0.034},{0.027,0.027}},
                along, barMat(M_GOLD), Math.abs(i)==4, false);
        }
    }

    // The existing stiles on the keeper's side divide eight bays. The first
    // pair stay shallow, leaving room below the journal for the unfolded gauze.
    void cabinets() {
        for (int i = 0; i < 8; i++) {
            Xf cell = WORK.mul(Xf.move((i - 3.5) * BAY, 0, 0));
            boolean rack = i == 2 || i == 4 || i == 7;
            double depth = rack ? 0.19 : i == 3 ? 0.137 : 0.056;
            oak(cell, BAY, 0.031, depth, 0, 0.117, depth/2 + 0.001);
            oak(cell, BAY, 0.039, depth, 0, 0.997, depth/2 + 0.001);
            if (i == 1 || i == 6) {
                for (int j = 0; j < 4; j++) {
                    if ((i==1 && j==2) || (i==6 && j<2)) {
                        // Open runners remain in the dark recess.
                        barBox(fittings,cell,.785,.187,.014,0,.241+.21*j,.019,M_BLACK);
                        for (int s : new int[]{-1,1}) barBox(fittings,cell,.025,.02,.023,.368*s,.17+.21*j,.035,M_BARK);
                        continue;
                    }
                    Xf face = cell.mul(Xf.move(0,0.241 + 0.21*j,0.024)).mul(Xf.rotZ(i==6 && j==2 ? -2.1 : 0));
                    oak(face, 0.785,0.194,0.026,0,0,0);
                    moulding(face.mul(Xf.move(0,0,0.013)), 0.765,0.174,0.015,0.009,grain(0.7,0.023));
                    if (i==6 && j==2) pull(face.mul(Xf.move(.083,-.031,.013)).mul(Xf.rotZ(32)),.185);
                    else pull(face.mul(Xf.move(0,0,0.013)), 0.185);
                }
            } else if (rack) {
                shelves(cell, i);
            } else if (i == 3) {
                chiller(cell);
            } else {
                for (int s : new int[] {-1,1}) {
                    Xf door = cell.mul(Xf.move(s*0.199, 0.553, 0.009));
                    field(door, 0.386, 0.823, false);
                    barLathe(fittings, 10, new double[][] {{0,0.02},{0.015,0.02},{0.024,0.008},{0.04,0.02},{0.05,0.016}},
                        door.mul(Xf.move(-0.109*s,0.249,0.01)).mul(Xf.rotX(90)), barMat(M_BRASS), true,false);
                    for (int h : new int[] {-1,1}) {
                        barBox(fittings,door,0.037,0.059,0.009,s*0.188,h*0.258,0.029,M_IRON);
                        barBox(fittings,door,0.01,0.073,0.013,s*0.2,h*0.258,0.034,M_BRASS);
                    }
                }
                if (i == 5) towel(cell);
            }
        }
    }

    void pull(Xf at, double width) {
        for (int s : new int[] {-1,1})
            barLathe(fittings, 8, new double[][] {{0,0.023},{0.007,0.023},{0.013,0.009},{0.048,0.009}},
                at.mul(Xf.move(width*s/2,0,0)).mul(Xf.rotX(90)), barMat(M_BRASS), true,false);
        barLimb(fittings, at, new double[] {-width/2,0,0.044}, new double[] {width/2,0,0.044}, 0.009,0.009,barMat(M_BRASS));
    }

    void towel(Xf cell) {
        pull(cell.mul(Xf.move(0,0.668,0.022)), 0.467);
        // A folded linen towel. The two tails settle at different lengths.
        double[][] yz = {{0.432,0.057},{0.635,0.055},{0.666,0.055},{0.679,0.061},
            {0.678,0.073},{0.664,0.079},{0.544,0.086},{0.39,0.084},{0.29,0.081}};
        int cols = 20;
        double[][][] p = new double[yz.length][cols+1][];
        for (int j = 0; j < yz.length; j++) {
            for (int i = 0; i <= cols; i++) {
                double u = (double) i / cols, drape = Math.abs(yz[j][0] - 0.668);
                double wave = Math.sin(u*19 + j*0.118) + 0.62*Math.sin(u*33);
                p[j][i] = cell.point((u-0.5)*(0.29 + drape*0.13) - 0.04, yz[j][0] + drape*(u-0.5)*0.28
                    + (j==yz.length-1 ? .024*Math.sin(i*17)+.058*Math.exp(-Math.pow(i-6,2)) : 0),
                    yz[j][1] + drape*wave*0.04);
            }
        }
        for (int j = 1; j < yz.length; j++) for (int i = 0; i < cols; i++)
            joinery.quad(p[j][i],p[j][i+1],p[j-1][i+1],p[j-1][i],patch(1542 + 25*i, 357, 25, 40));
    }

    void shelves(Xf cell, int bay) {
        for (int s : new int[] {-1,1}) oak(cell,0.025,0.846,0.19,s*0.387,0.555,0.096);
        for (double y : new double[] {0.481, 0.766}) oak(cell,0.75,0.023,0.19,0,y-0.0115,0.096);
        for (double y : new double[] {0.133,0.481}) {
            if (bay == 4 && y > 0.4) continue;
            barLimb(fittings,cell,new double[] {-0.382,y+0.07,0.162},new double[] {0.382,y+0.07,0.162},
                0.006,0.006,barMat(M_BRASS));
        }
        // The racks have been stripped. A few wet marks are all that is left
        // of a row of bottles, and the empty food carton has lost its flaps.
        for (int j=0;j<3;j++) {
            double y = j == 0 ? .133 : j == 1 ? .481 : .766;
            for (int i=0;i<5;i++) {
                if ((i+j+bay)%4==0) continue;
                BarBack.ring(fittings,cell.mul(Xf.move(-.296+i*.119,y,.086+.022*wear.nextDouble())),bay*6+j+i);
            }
        }
        if (bay == 4) {
            Xf box = cell.mul(Xf.move(-.186,.133,.085)).mul(Xf.rotY(-3));
            barBox(fittings,box,.29,.01,.135,0,.005,0,M_BARK);
            for (int s : new int[]{-1,1}) {
                barBox(fittings,box,.009,.139,.135,s*.141,.069,0,M_CARDBOARD);
                barBox(fittings,box,.29,.138,.007,0,.069,s*.067,M_CARDBOARD);
            }
            barSheet(fittings,box,.259,.126,0,.072,.071,0,barPic(P_CARDBOARD));
            barBox(fittings,box.mul(Xf.move(.141,.138,0)).mul(Xf.rotZ(-62)),.007,.085,.134,0,.0425,0,M_CARDBOARD);
            barPlate(fittings,cell.mul(Xf.move(-.219,.481,.085)));
            Xf tin = cell.mul(Xf.move(.182,.523,.081)).mul(Xf.rotY(6)).mul(Xf.rotZ(-90));
            barLathe(fittings,12,new double[][]{{0,.042},{.116,.042}},tin,barPic(P_CAN_PEACHES),false,true,true);
            barLathe(fittings,12,new double[][]{{.116,.042},{.117,.039},{.018,.039}},tin,barMat(M_METAL),true,false);
            barFlat(fittings,cell,.234,.149,.112,.768,.102,5,barPic(P_NEWS));
        } else if (bay == 2) {
            BarBack.empty(fittings,cell.mul(Xf.move(.292,.133,.1)),M_BROWN,13,true);
            BarBack.chips(fittings,cell.mul(Xf.move(.091,.134,.092)),.217,.072,M_BROWN_E,107);
            BarBack.empty(fittings,cell.mul(Xf.move(-.306,.52,.09)).mul(Xf.rotY(4)).mul(Xf.rotZ(-90)),M_GREEN_E,14,false);
            barShot(fittings,cell.mul(Xf.move(-.171,.766,.105)),false);
        } else {
            BarBack.empty(fittings,cell.mul(Xf.move(.302,.133,.092)).mul(Xf.rotY(-18)),M_BROWN_E,64,false);
            BarBack.chips(fittings,cell.mul(Xf.move(.145,.481,.106)),.317,.066,M_GLASS,163);
            barPint(fittings,cell.mul(Xf.move(-.258,.906,.075)).mul(Xf.rotX(180)),false);
        }
    }

    // Old underbar cooler. The louvres are open at the bottom, above the grille.
    void chiller(Xf cell) {
        jukeBox(fittings,cell,0.794,0.844,0.117,0,0.553,0.061,barMat(M_METAL));
        barBox(fittings,cell,0.74,0.577,0.013,0,0.66,0.12,M_IRON);
        jukeBox(fittings,cell,0.721,0.559,0.021,0,0.66,0.136,barPic(P_WSTEEL));
        jukeBox(fittings,cell,0.742,0.192,0.007,0,0.251,0.123,barMat(M_IRON));
        for (int i = 0; i < 7; i++) {
            jukeBox(fittings,cell.mul(Xf.move(-0.055,0.176+0.025*i,0.132)).mul(Xf.rotX(-25)),
                0.57,0.019,0.006,0,0,0,jukeWorn(P_WSTEEL,wear));
        }
        barLathe(fittings,14,new double[][] {{0,0.039},{0.014,0.035},{0.028,0.032}},
            cell.mul(Xf.move(0.299,0.25,0.126)).mul(Xf.rotX(90)),barMat(M_ASH),true,false);
        barBox(fittings,cell,0.004,0.022,0.004,0.299,0.262,0.155,M_TIN);
        barSheet(joinery,cell,0.211,0.093,-0.215,0.847,0.148,0,patch(1764,130,281,122));
        pull(cell.mul(Xf.move(0.286,0.69,0.147)).mul(Xf.rotZ(90)),0.272);
    }

    static int keyColor(int x, int y) {
        return x == 9 && y <= 1 ? M_JRED : x >= 7 ? M_JGREEN : x < 4 ? M_TIN : M_CREAM;
    }

    // Beyond the radio, at the end outside the menu camera's field: a dead
    // till, raised key banks, its last receipt still caught in the feed.
    void till(Xf at) {
        barBox(fittings,at,0.476,0.102,0.445,0,0.051,0,M_IRON);
        // The till was pried out. Its empty cash tray is still open.
        barBox(fittings,at,.453,.078,.008,0,.051,.225,M_BLACK);
        barBox(fittings,at,.44,.009,.157,0,.017,.302,M_COAL);
        for (int j=-3;j<=3;j++) barBox(fittings,at,.007,.047,.155,j*.072,.044,.301,M_IRON);
        jukeBox(fittings,at,.452,.072,.014,0,.051,.385,barPic(P_WSTEEL));
        barBox(fittings,at,.115,.012,.006,-.101,.062,.395,M_COAL);
        barLathe(fittings,12,new double[][] {{0,.014},{.005,.014}},
            at.mul(Xf.move(.19,.051,.394)).mul(Xf.rotX(90)),barMat(M_BLACK),true,false);
        for (int s : new int[] {-1,1}) {
            barBox(fittings,at,0.035,0.147,0.392,0.185*s,0.173,-0.009,M_CREAM);
            for (int i = 0; i < 7; i++) {
                barBox(fittings,at,0.003,0.046,0.008,0.203*s,0.208,-0.168+i*0.019,M_IRON);
            }
        }
        barBox(fittings,at,0.34,0.154,0.389,0,0.179,-0.008,M_STEEL);
        barBox(fittings,at,0.405,0.123,0.144,0,0.258,-0.133,M_CREAM);
        barBox(fittings,at,0.229,0.072,0.012,0.074,0.277,-0.059,M_BLACK);
        barBox(fittings,at,0.211,0.055,0.006,0.074,0.277,-0.052,M_WELL);
        barSheet(joinery,at.mul(Xf.rotY(180)),0.16,0.03,0,0.274,0.206,0,patch(1540,259,504,89));
        barSheet(joinery,at,0.142,0.027,0,0.165,0.188,0,patch(1540,259,504,89));
        Xf keys = at.mul(Xf.move(0,0.259,0.073)).mul(Xf.rotX(5));
        barBox(fittings,keys,0.353,0.022,0.233,0,0,0,M_IRON);
        for (int y = 0; y < 5; y++) for (int x = 0; x < 10; x++) {
            if (y == 0 && x == 9 || x == 2 && y == 1 || x == 3 && y == 3 || y == 4 && x == 8) continue;
            int mat = keyColor(x,y);
            boolean enter = y == 1 && x == 9;
            double cx = (x-4.5)*0.033, cz = (2-y)*0.042 + (enter ? 0.021 : 0);
            barBox(fittings,keys,0.027,0.016,enter ? 0.078 : 0.036,cx,0.017,cz,mat);
            barFlat(joinery,keys,0.026,0.016,cx,0.02545,cz,0,patch(1538+51*x,408+21*y,47,17));
        }
        barBox(fittings,at,0.119,0.005,0.018,-0.115,0.32,-0.122,M_COAL);
        Xf paper = at.mul(Xf.move(-0.115,0.32,-0.122));
        double[][] edges = {{0,0},{0.037,0.006},{0.071,0.018},{0.093,0.043},{0.109,0.072}};
        for (int i = 1; i < edges.length; i++) {
            double[] lo = edges[i-1], hi = edges[i];
            joinery.quad(paper.point(-0.047,lo[0],lo[1]),paper.point(0.047,lo[0],lo[1]),
                paper.point(0.047,hi[0],hi[1]),paper.point(-0.047,hi[0],hi[1]),patch(1537,252-i*30,217,30));
        }

        // Two drafts. The third coaster was always for Buddy (author, 13 Dec).
        for (int i = 0; i < 3; i++) {
            Xf mat = at.mul(Xf.move(-0.49-i*0.19,0,-0.165+i*0.055)).mul(Xf.rotY(i==0 ? 168 : 203));
            barLathe(fittings,20,new double[][] {{0,0.057},{0.004,0.057}},mat,barMat(M_CARDBOARD),false,false);
            roundel(mat.mul(Xf.move(0,0.004,0)).mul(Xf.rotX(-90)), 0.057, 20);
            if (i == 0) barTumbler(fittings,mat.mul(Xf.move(0.009,0.004,-0.006)));
        }
        barTumbler(fittings,at.mul(Xf.move(-0.636,0.036,0.064)).mul(Xf.rotY(33)).mul(Xf.rotZ(-88)));
        Xf spike = at.mul(Xf.move(.324,.001,-.034));
        barLathe(fittings,20,new double[][]{{0,.056},{.013,.051},{.018,.024}},spike,barMat(M_BRASS),true,true);
        for (int j=0; j<13; j++) {
            barFlat(fittings,spike,.084,.144,.003*j/13.,.019+.0017*j,-.015,21*Math.sin(j*1.1),barMat(j%3==0?M_TOWEL:M_PAPER));
        }
        barLathe(fittings,8,new double[][]{{.018,.0035},{.13,.003},{.148,.0005}},spike,barMat(M_TIN),false,false);
        for (double[] coin : new double[][] {{-0.35,0.062},{-0.371,0.036},{-0.39,0.089},{-0.434,-0.012}}) {
            barLathe(fittings,12,new double[][] {{0,0.012},{0.002,0.012}},at.mul(Xf.move(coin[0],0,coin[1])),
                barMat(coin[0]<-0.39 ? M_COPPER : M_CHROME),true,false);
        }
    }
}
