import java.awt.BasicStroke;
import java.awt.Color;
import java.awt.Font;
import java.awt.GradientPaint;
import java.awt.Graphics2D;
import java.awt.RenderingHints;
import java.awt.geom.AffineTransform;
import java.awt.geom.Path2D;
import java.awt.image.BufferedImage;
import java.io.IOException;
import java.util.Random;

/**
 * Behind the menu camera, 13 Dec 2026 (author). The saloon's old liquor cabinet,
 * the service door and the last of the stock. Work left to right as seen from the
 * bar: x to the right, y up, z out of the wall, metres. Static with two textures.
 */
final class BarBack extends MenuGen {
    private static final Xf WALL = Xf.move(0, 0, BAR_REAR).mul(Xf.rotY(180));
    private final Mesh things = new Mesh(), art = new Mesh();
    private final Random r = new Random(19930707);

    static void build() throws IOException {
        BarBack b = new BarBack();
        b.sheet();
        b.cabinet();
        b.stores();
        b.door();
        barFinish(b.things, "bar_keeper");
        barFinish(b.art, "bar_keeper_art");
    }

    private static final Color GILT = new Color(217, 180, 110);
    private static final Color EDGE = new Color(250, 223, 161);
    private static final Color TAR = new Color(25, 29, 29);
    private static final Color CLARET = new Color(105, 38, 29);
    private static final Color CREAM = new Color(235, 218, 180);

    // Gilt lettering under the glass. The lines in the medallion are a bend in
    // the river at sunset, seen between the banks and the split rail fences.
    private void engraving(Graphics2D g) {
        g.setColor(GILT);
        for (int j : new int[]{19, 26}) {
            g.setStroke(new BasicStroke(j == 19 ? 4 : 2));
            g.drawRoundRect(j, j, 1152 - j * 2, 648 - j * 2, 102, 102);
        }
        for (int sx : new int[]{-1, 1}) for (int sy : new int[]{-1, 1}) {
            AffineTransform base = g.getTransform();
            g.translate(576, 324);
            g.scale(sx, sy);
            g.translate(-576, -324);
            g.drawArc(43, 43, 150, 150, 104, 60);
            for (int i = 0; i < 7; i++) {
                g.fillOval(69 + i * 18, 68 - (int)(15 * Math.sin(i * .49)), 8, 8);
                g.fillOval(68 - (int)(15 * Math.sin(i * .49)), 69 + i * 18, 8, 8);
            }
            g.setTransform(base);
        }
        g.setColor(GILT);
        g.setStroke(new BasicStroke(4));
        g.drawOval(417, 48, 318, 159);
        g.setStroke(new BasicStroke(2));
        g.drawOval(424, 54, 304, 147);
        Graphics2D seal = (Graphics2D) g.create();
        seal.clip(new java.awt.geom.Ellipse2D.Double(429, 60, 294, 135));
        for (int i = 0; i < 41; i++) {
            double a = Math.PI * i / 40;
            seal.drawLine(576 + (int)(34 * Math.cos(a)), 132 - (int)(34 * Math.sin(a)),
                576 + (int)(150 * Math.cos(a)), 132 - (int)(150 * Math.sin(a)));
        }
        seal.fillOval(547, 103, 58, 58);
        for (int j = 0; j < 2; j++) {
            int[] y = {148, 122, 102, 120, 132, 124, 134, 121, 93, 88, 98, 115, 145, 210, 210};
            int[] x = {422, 446, 482, 511, 540, 564, 595, 620, 670, 692, 705, 720, 736, 736, 422};
            seal.setColor(j == 0 ? TAR : GILT);
            for (int i = 0; i < y.length; i++) y[i] += j * 5;
            seal.fillPolygon(x, y, x.length);
        }
        seal.setColor(TAR);
        Path2D river = new Path2D.Double();
        river.moveTo(508, 202);
        river.curveTo(515, 163, 707, 164, 548, 145);
        river.curveTo(536, 143, 554, 139, 577, 139);
        river.curveTo(550, 143, 553, 142, 572, 145);
        river.curveTo(709, 160, 572, 171, 605, 202);
        seal.fill(river);
        for (int i = 0; i < 21; i++) {
            int x = i < 11 ? 435 + i * 9 : 634 + (i - 11) * 9;
            int y = i < 11 ? 130 + i * 3 : 155 - (i - 11) * 3;
            int h = 12 + r.nextInt(32);
            seal.fillPolygon(new int[]{x - 6, x, x + 7}, new int[]{y, y - h, y}, 3);
            seal.fillRect(x - 1, y - 2, 3, 5);
        }
        for (int side : new int[]{-1, 1}) {
            for (int i = 0; i < 7; i++) {
                int x = 576 + side * (62 + i * 15);
                int y = 166 + (int)(i * 3.2);
                seal.fillRect(x - 2, y - i - 4, 4, 12 + 2 * i);
                seal.drawLine(x, y, x + 15 * side, y + 3);
                seal.drawLine(x, y + 5, x + 15 * side, y + 9);
            }
        }
        seal.dispose();
        g.setFont(new Font("Georgia", Font.ITALIC, 36));
        centred(g, "Est.", 327, 151);
        centred(g, "1869", 825, 151);
        String s = "COPPER BEND";
        g.setFont(new Font("Georgia", Font.BOLD, 118));
        int width = g.getFontMetrics().stringWidth(s);
        int start = 0;
        for (int i = 0; i < s.length(); i++) {
            int len = g.getFontMetrics().charWidth(s.charAt(i));
            double f = (start + len * .5) / width - .5;
            Graphics2D letter = (Graphics2D) g.create();
            letter.translate(576 + f * 1010, 343 + f * f * 172);
            letter.rotate(Math.atan(f * .34));
            letter.scale(1010.0 / width, 1.28);
            for (int n = 0; n < 3; n++) {
                letter.setColor(n == 0 ? TAR : n == 1 ? CLARET : EDGE);
                letter.drawString(s.substring(i, i + 1), -len / 2 + 6 - n * 3, 10 - n * 5);
            }
            start += len;
            letter.dispose();
        }
        g.setColor(GILT);
        g.setStroke(new BasicStroke(3));
        g.drawArc(-50, 378, 1252, 270, 28, 124);
        g.setFont(new Font("Georgia", Font.BOLD, 47));
        centred(g, "KENTUCKY STRAIGHT BOURBON", 576, 478);
        g.setFont(new Font("Georgia", Font.ITALIC, 32));
        centred(g, "Distilled & bottled on the river", 576, 549);
        for (int sign : new int[]{-1, 1}) {
            g.drawLine(576 + sign * 306, 538, 576 + sign * 471, 538);
            g.drawLine(576 + sign * 323, 549, 576 + sign * 437, 549);
        }
        g.fillPolygon(new int[]{554, 576, 598, 576}, new int[]{587, 575, 587, 599}, 4);
    }

    // Fractures split the silver backing into islands. Each catches a slightly
    // different amount of light. Missing pieces go almost black.
    private void fracture(Graphics2D g) {
        int n = 15;
        int[][] xx = new int[n][9], yy = new int[n][9];
        int x = 922, y = 213;
        for (int i = 0; i < n; i++) {
            xx[i][0] = x;
            yy[i][0] = y;
            double a = (i + r.nextDouble() * .72) * Math.PI * 2 / n;
            for (int k = 1; k < 9; k++) {
                double d = 13 * Math.pow(1.82, k - 1) * (.8 + r.nextDouble() * .42);
                a += (r.nextDouble() - .5) * .11;
                xx[i][k] = x + (int)(Math.cos(a) * d);
                yy[i][k] = y + (int)(Math.sin(a) * d);
            }
        }
        for (int i = 0; i < n; i++) {
            int j = (i + 1) % n;
            Path2D facet = new Path2D.Double();
            facet.moveTo(x, y);
            for (int k = 1; k < 9; k++) facet.lineTo(xx[i][k], yy[i][k]);
            for (int k = 8; k > 0; k--) facet.lineTo(xx[j][k], yy[j][k]);
            facet.closePath();
            g.setColor(i == 14 ? new Color(25, 19, 18) : i % 2 == 0
                ? new Color(11, 12, 12, 18 + r.nextInt(42)) : new Color(185, 212, 213, 11 + r.nextInt(26)));
            g.fill(facet);
            for (int k = 1; k <= 6; k++) if (k < 3 || r.nextDouble() > .58) {
                int p = xx[i][k], q = yy[i][k], a = xx[j][k], b = yy[j][k];
                g.setColor(TAR);
                g.setStroke(new BasicStroke(k > 3 ? 2 : 4));
                g.drawLine(p, q, a, b);
                g.setColor(new Color(174, 193, 184));
                g.setStroke(new BasicStroke(1.1f));
                g.drawLine(p, q + 2, a, b + 1);
            }
        }
        for (int i = 0; i < n; i++) {
            g.setColor(TAR);
            g.setStroke(new BasicStroke(i % 3 == 0 ? 6 : 3));
            g.drawPolyline(xx[i], yy[i], 9);
            g.translate(1, -2);
            g.setColor(new Color(187, 211, 207, 165));
            g.setStroke(new BasicStroke(1.45f));
            g.drawPolyline(xx[i], yy[i], 9);
            g.translate(-1, 2);
        }
        for (int i = 0; i < 130; i++) {
            g.setColor(i % 2 == 0 ? TAR : CREAM);
            g.fillRect(x + (int)(r.nextGaussian() * 14), y + (int)(r.nextGaussian() * 14), 2 + r.nextInt(6), 2 + r.nextInt(6));
        }
    }

    private void mirror(Graphics2D g) {
        g.clipRect(0, 0, 1152, 648);
        g.setPaint(new GradientPaint(0, 34, new Color(27, 38, 38), 260, 585, new Color(74, 91, 94)));
        g.fillRect(0, 0, 1152, 648);
        for (int i = 0; i < 43; i++) {
            int x = r.nextInt(1700) - 300;
            int w = 3 + r.nextInt(95);
            g.setColor(new Color(206, 221, 204, 3 + r.nextInt(14)));
            g.fillPolygon(new int[]{x, x + w, x + w - 260, x - 260}, new int[]{0, 0, 648, 648}, 4);
        }
        engraving(g);
        for (int i = 0; i < 4400; i++) {
            int x = r.nextInt(1152), y = r.nextInt(648);
            int d = Math.min(Math.min(x, 1152 - x), Math.min(y, 648 - y));
            g.setColor(i % 2 == 0 ? new Color(22, 23, 19, 95) : new Color(73, 62, 49, 77));
            int w = d < 31 ? 20 : 5;
            g.fillOval(x, y, 1 + r.nextInt(w), 1 + r.nextInt(w));
        }
        fracture(g);
        g.dispose();
    }

    private void chalk(Graphics2D g) {
        g.setColor(new Color(38, 53, 49));
        g.fillRect(0, 0, 512, 720);
        for (int i = 0; i < 300; i++) {
            g.setColor(new Color(212, 215, 187, 2 + r.nextInt(7)));
            g.fillOval(r.nextInt(530) - 170, r.nextInt(720), r.nextInt(310), r.nextInt(50));
        }
        g.setColor(new Color(197, 194, 165));
        g.drawRect(20, 20, 472, 680);
        g.drawRect(25, 25, 462, 670);
        g.setColor(GILT);
        g.setFont(new Font("Georgia", Font.BOLD | Font.ITALIC, 56));
        centred(g, "On Tap", 256, 116);
        for (int x : new int[]{72, 392}) {
            g.drawLine(x, 91, x + 48, 91);
            g.drawLine(x + 5, 96, x + 43, 96);
        }
        String[] line = {"House lager", "Brown ale", "Porter", "Root beer"};
        String[] price = {"1.25", "1.50", "2.00", " .75"};
        g.setFont(new Font("Segoe Print", Font.BOLD, 39));
        for (int i = 0; i < line.length; i++) {
            int y = 204 + i * 75;
            g.setColor(CREAM);
            g.drawString(line[i], 57, y);
            g.drawString(price[i], 357, y - 4);
            for (int x = g.getFontMetrics().stringWidth(line[i]) + 76; x < 340; x += 16) g.fillOval(x, y - 5, 4, 4);
            if (i == 1 || i == 2) {
                g.setColor(new Color(114, 125, 115));
                g.setStroke(new BasicStroke(5));
                g.drawLine(51, y - 1, 455, y - 27);
            }
        }
        g.setColor(GILT);
        g.setFont(new Font("Georgia", Font.BOLD, 29));
        centred(g, "FRIDAY    •    JULY 9", 256, 503);
        g.drawLine(95, 521, 417, 521);
        g.setColor(CREAM);
        g.setFont(new Font("Segoe Print", Font.BOLD, 52));
        centred(g, "Live music", 256, 593);
        g.setFont(new Font("Segoe Print", Font.PLAIN, 30));
        centred(g, "8 PM  -  No cover", 256, 656);
        g.dispose();
    }

    private void prints(Graphics2D g) {
        g.setColor(CLARET);
        g.fillRect(1664, 0, 384, 128);
        g.setColor(CREAM);
        g.setStroke(new BasicStroke(4));
        g.drawRoundRect(1676, 12, 360, 104, 22, 22);
        g.setFont(new Font("SansSerif", Font.BOLD, 48));
        centred(g, "STAFF ONLY", 1856, 82);
        String[] label = {"COPPER", "SUMAC", "RIVER", "CEDAR"};
        String[] label2 = {"BEND", "VALLEY", "BELL", "HILL"};
        String[] liquor = {"BOURBON", "RED WINE", "DRY GIN", "RYE"};
        Color[] band = {CLARET, new Color(51, 72, 34), new Color(43, 79, 88), TAR};
        for (int i = 0; i < 4; i++) {
            int x = 1760 + 192 * (i % 2), y = 128 + (i / 2) * 192;
            g.setColor((i % 2 == 0) ? CREAM : band[i]);
            g.fillRect(x - 96, y, 192, 192);
            g.setColor((i % 2 == 0) ? band[i] : GILT);
            g.drawRoundRect(x - 82, y + 11, 164, 170, 35, 35);
            g.fillOval(x - 17, y + 23, 34, 34);
            g.setFont(new Font("Georgia", Font.BOLD, 28));
            centred(g, label[i], x, y + 91);
            centred(g, label2[i], x, y + 123);
            g.fillRect(x - 69, y + 135, 138, 29);
            g.setColor((i % 2 == 0) ? CREAM : band[i]);
            g.setFont(new Font("SansSerif", Font.BOLD, 18));
            centred(g, liquor[i], x, y + 156);
        }
        g.setColor(new Color(179, 147, 104));
        g.fillRect(1664, 512, 384, 208);
        g.setColor(new Color(75, 43, 29));
        g.setFont(new Font("Serif", Font.BOLD, 52));
        centred(g, "COPPER", 1856, 581);
        centred(g, "BEND", 1856, 632);
        g.setFont(new Font("Monospaced", Font.BOLD, 23));
        centred(g, "12 x 750 ML   LOT  //  23", 1856, 677);
        g.drawRect(1681, 530, 350, 169);
    }

    // The four cut boards share a grain direction. A separate painted board is
    // exposed through the chipped finish of the old service door.
    private void grain(BufferedImage img, int ox, int oy, int w, int h, int seed, int red, int green, int blue) {
        for (int j = 0; j < h; j++) for (int i = 0; i < w; i++) {
            double knot = Math.exp(-Math.pow((i - w * .27) / 58, 2) - Math.pow((j - h * .37) / 14, 2));
            double f = j + 15 * vnoise(i * .004, j * .017, 16, seed) + 10 * knot;
            double n = fbm(i * .008, f * .16, 16, seed, 3) - .5;
            double k = 1 + .6 * n + .11 * Math.sin(f * 2.8) - .4 * knot;
            if (seed == 4) {
                k = 1 + .16 * n + .3 * (fbm(i * .014, j * .017, 32, 54, 4) - .5);
                if (n < -.31) {
                    img.setRGB(i + ox, j + oy, 0xff794627);
                    continue;
                }
            }
            double rot = smooth(.44,.8,fbm(i*.017,j*.022,32,104+seed,4));
            double grey = 24 * rot + 10 * smooth(.6,.9,vnoise(i*.02,j*.04,64,492));
            k *= 1 - .52 * rot;
            img.setRGB(i + ox, j + oy, new Color((int)(k * red + grey), (int)(k * green + grey), (int)(k * blue + grey)).getRGB());
        }
    }

    private void sheet() throws IOException {
        BufferedImage img = new BufferedImage(BA, BA, BufferedImage.TYPE_INT_RGB);
        Graphics2D g = img.createGraphics();
        g.setRenderingHint(RenderingHints.KEY_ANTIALIASING, RenderingHints.VALUE_ANTIALIAS_ON);
        g.setRenderingHint(RenderingHints.KEY_TEXT_ANTIALIASING, RenderingHints.VALUE_TEXT_ANTIALIAS_ON);
        mirror((Graphics2D) g.create());
        chalk((Graphics2D) g.create(1152, 0, 512, 720));
        prints(g);
        grain(img, 0, 648, 1152, 94, 0, 84, 48, 29);
        grain(img, 0, 742, 1152, 94, 1, 109, 61, 35);
        grain(img, 0, 836, 1152, 94, 2, 62, 33, 23);
        grain(img, 0, 930, 1152, 94, 3, 140, 96, 59);
        grain(img, 1152, 720, 896, 304, 4, 56, 93, 82);
        g.setStroke(new BasicStroke(.96f));
        for (int i = 0; i < 24000; i++) {
            int x = r.nextInt(2048), y = r.nextInt(1024);
            g.setColor(i % 2 == 0 ? new Color(37, 22, 9, 69) : new Color(248, 224, 187, 49));
            g.drawLine(x, y, x + r.nextInt(11), y + r.nextInt(3));
        }
        // The leak has reached the silver and stained the edges of the chalk.
        Random rain = new Random(3011);
        for (int i = 0; i < 110; i++) {
            int x = rain.nextInt(1664);
            int y = rain.nextInt(80) - 60;
            int len = 19 + (int)(422 * Math.pow(rain.nextDouble(), 4));
            int w = 3 + rain.nextInt(29);
            g.setPaint(new GradientPaint(x, y, new Color(50,42,30,108), x, y+len, new Color(139,118,83,10)));
            g.fillPolygon(new int[]{x,x+w,x+w/3+1,x+w/3-2},new int[]{y,y,y+len,y+len},4);
        }
        g.dispose();
        for (int y = 0; y < BA / 2; y++) for (int x = 0; x < BA; x++)
            img.setRGB(x, BA - 1 - y, img.getRGB(x, y));
        save(img, "textures/knoxmenu/bar_keeper_art.png");
    }

    private Xf at(double x, double y, double z) {
        return WALL.mul(Xf.move(x, y, z));
    }

    private void box(int m, double x, double y, double z, double w, double h, double d) {
        barBox(things, WALL, w, h, d, x, y, z, m);
    }

    private void board(int mat, double x, double y, double z, double w, double h, double d) {
        Xf f = at(x, y, z);
        if (h > w) {
            double tmp = h;
            h = w;
            w = tmp;
            f = f.mul(Xf.rotZ(90));
        }
        int width = Math.min(1152, (int)(480 * w) + 250);
        double[] uv = mat == 4 ? barCell(1156, 724, 888, 296)
            : barCell(r.nextInt(1153 - width), 652 + mat * 94, width, 86);
        art.box(w, h, d, f, uv, uv);
    }

    private void rod(int m, double x, double y, double z, double xx, double yy, double zz, double rad) {
        barLimb(things, WALL, new double[]{x, y, z}, new double[]{xx, yy, zz}, rad, rad, barMat(m));
    }

    private void pull(double x, double y, double z, double w) {
        for (int s : new int[]{-1, 1}) {
            double a = x + s * w * .5;
            box(M_DARK, a, y, z, .028, .038, .009);
            rod(M_BRASS, a, y, z, a, y, z + .032, .01);
        }
        rod(M_BRASS, x - w * .5 - .008, y, z + .032, x + w * .5 + .008, y, z + .032, .01);
    }

    private void cupboard(double x, double width, int count, double depth) {
        double w = (width - .1) / count;
        box(M_DARK, x, .019, depth * .45, width - .019, .038, depth * .9);
        board(2, x, .46, depth / 2, width, .868, depth);
        board(0, x, .076, depth + .009, width, .088, .04);
        for (int i = 0; i < count; i++) {
            double a = x + (i - (count - 1) * .5) * w;
            if (a > -.79 && a < -.18 || a < -2.95) {
                box(M_BLACK, a, .805, depth + .005, w - .019, .145, .01);
                for (int s : new int[]{-1,1})
                    box(M_PLANK, a + s * (w * .5 - .03), .76, depth + .013, .018, .013, .026);
            } else {
                board(1, a, .805, depth + .023, w - .018, .156, .044);
                if (a < 1.2) pull(a, .805, depth + .046, .114);
                else for (int s : new int[]{-1,1})
                    box(M_COAL, a + s * .057,.805,depth+.045,.012,.014,.006);
            }
            if (a > 1.8 || a > -2.5 && a < -2.1) {
                box(M_COAL, a,.417,depth+.003,w-.018,.566,.006);
                board(2,a,.283,depth+.011,w-.023,.024,.021);
                continue;
            }
            board(0, a, .417, depth + .011, w - .016, .565, .022);
            for (int s : new int[]{-1, 1}) {
                board(1, a + s * (w * .5 - .04), .417, depth + .034, .058, .568, .024);
                board(1, a, .417 + s * .253, depth + .034, w - .138, .062, .024);
            }
            rod(M_BRASS, a + (i % 2 == 0 ? 1 : -1) * (w * .5 - .101), .599, depth + .021,
                a + (i % 2 == 0 ? 1 : -1) * (w * .5 - .101), .599, depth + .057, .018);
        }
    }

    // The remains of the stock (author, 13 Dec). Fit the torn bands to the
    // glass. Long strips are missing, with fibres of paper left either side.
    static void empty(Mesh m, Xf at, int glass, int seed, boolean broken) {
        Random g = new Random(seed);
        double h = .155 + .052 * g.nextDouble(), radius = .034 + .005 * g.nextDouble();
        double[] uv = barMat(glass);
        if (!broken) {
            barLathe(m,14,new double[][]{{0,radius},{h,radius},{h+.033,.015},
                {h+.091,.012},{h+.092,.015},{h+.104,.015},{h+.104,.009},{h+.064,.01}},
                at,uv,false,true);
            barLathe(m,10,new double[][]{{h+.061,.011},{h+.064,.011}},at,barMat(M_COAL),true,false);
        } else {
            // Half a bottle, irregular glass rim with an inner wall.
            double[] edge = new double[15];
            for (int i=0;i<14;i++) edge[i] = .054 + Math.pow(g.nextDouble(),2) * .098;
            edge[14] = edge[0];
            for (int i=0;i<14;i++) {
                double a = Math.PI*i/7, b = Math.PI*(i+1)/7;
                double x = radius*Math.cos(a), z = radius*Math.sin(a), u = radius*Math.cos(b), v = radius*Math.sin(b);
                m.quad(at.point(x,0,z),at.point(x,edge[i],z),at.point(u,edge[i+1],v),at.point(u,0,v),uv);
                m.quad(at.point(x,edge[i],z),at.point(.91*x,edge[i],.91*z),at.point(.91*u,edge[i+1],.91*v),
                    at.point(u,edge[i+1],v),barMat(M_GLASS));
                m.quad(at.point(.91*u,0,.91*v),at.point(.91*u,edge[i+1],.91*v),at.point(.91*x,edge[i],.91*z),
                    at.point(.91*x,0,.91*z),uv);
            }
            barLathe(m,14,new double[][]{{0,radius},{.007,radius}},at,uv,true,true);
            return;
        }
        if (seed % 3 == 0) return;
        double[] label = barPic(seed % 2 == 0 ? P_LABEL_BEER : P_LABEL_WHISKEY);
        double[] lo = new double[15], hi = new double[15];
        for (int i = 0; i < 15; i++) {
            lo[i] = .014 + .022 * g.nextDouble();
            hi[i] = h - .029 - .02 * g.nextDouble();
        }
        int cut = 4 + g.nextInt(7);
        for (int i=0;i<14;i++) {
            if (i>=cut && i<cut+3 || i==1) continue;
            double a = Math.PI*i/7, b = Math.PI*(i+1)/7;
            double x = (radius+.0009)*Math.cos(a), z = (radius+.0009)*Math.sin(a);
            double u = (radius+.0009)*Math.cos(b), v = (radius+.0009)*Math.sin(b);
            double u0 = label[2] + (label[0]-label[2])*(i%7)/7;
            double u1 = label[2] + (label[0]-label[2])*(1+i%7)/7;
            double[] s = {u1,label[1],u0,label[3]};
            if (i==cut-1 || i==2) {
                m.tri(at.point(u,lo[i+1],v),at.point(x,lo[i],z),at.point(x,hi[i],z),
                    new double[]{u1,s[1]},new double[]{u0,s[1]},new double[]{u0,s[3]});
            } else m.quad(at.point(u,lo[i+1],v),at.point(x,lo[i],z),at.point(x,hi[i],z),at.point(u,hi[i+1],v),s);
        }
    }

    // Broken rings left on the shelves and the spill of fragments. A sliver
    // on edge catches the light even from level with the counter.
    static void ring(Mesh m, Xf at, int seed) {
        Random r = new Random(seed);
        double radius = .03 + r.nextDouble()*.016;
        for (int i = 0; i < 16; i++) {
            if (r.nextDouble() < .24) continue;
            double a = Math.PI*i/8, b = Math.PI*(i+1)/8;
            double p = radius * (.74+.2*r.nextDouble());
            m.quad(at.point(radius*Math.cos(a),.001,radius*Math.sin(a)),at.point(p*Math.cos(a),.001,p*Math.sin(a)),
                at.point(p*Math.cos(b),.001,p*Math.sin(b)),at.point(radius*Math.cos(b),.001,radius*Math.sin(b)),
                barMat(seed%3==0 ? M_DARK : M_PLANK));
        }
    }

    static void chips(Mesh m, Xf at, double width, double depth, int glass, int seed) {
        Random r = new Random(seed);
        for (int i=0;i<16;i++) {
            Xf f = at.mul(Xf.move((r.nextDouble()-.5)*width,.001 + .002*r.nextDouble(),
                (r.nextDouble()-.5)*depth)).mul(Xf.rotY(r.nextDouble()*360));
            double w = .003 + r.nextDouble()*.019, l = w*(1.1 + r.nextDouble()*1.7);
            double[] a = f.point(-w,0,0), b = f.point(0,.003+r.nextDouble()*.009,l), c = f.point(w,0,.004);
            double[] tex = barMat(i%5==1 ? M_GLASS : glass);
            m.tri(a,b,c,tex,tex,tex);
            m.quad(a,b,f.point(0,.001,l),f.point(-w,0,.003),barMat(M_STEEL));
        }
    }

    private void wing(double x, double w, boolean left) {
        board(2, x, 1.68, .067, w, 1.55, .038);
        for (int j = 0; j < 3; j++) {
            double y = 1.382 + j * .407;
            if (left && j == 1) {
                // Both halves still held at the sides. Their splintered ends
                // have slipped down to just above the shelf below.
                for (int side : new int[]{-1,1}) {
                    Xf half = at(x+side*1.065,y-.018,.177).mul(Xf.rotZ(side*(side<0 ? 17 : 12)));
                    double[] uv = barCell(18,657,912,76);
                    art.box(1.02,.036,.212,half.mul(Xf.move(-side*.51,0,0)),uv,uv);
                    for (int n=0;n<6;n++) {
                        double reach = .027 + .077*r.nextDouble();
                        barBox(things,half,reach,.026,.031,-side*(1.02+reach*.5),0,.034*(n-2.5),M_CUT);
                    }
                }
                continue;
            }
            board(0, x, y - .018, .168, w - .05, .036, .233);
            if (left || j!=2) box(M_BRASS, x, y - .026, .287, w - .08, .007, .01);
            for (int n=0; n<(left?12:5); n++)
                ring(things,at(x - w*.5 + .21 + .119*n,y,.16 + .055*r.nextDouble()),j*27+n);
        }
        if (left) {
            empty(things, at(-3.17,1.382,.201),M_GREEN_E,53,true);
            chips(things,at(-2.872,1.382,.18),.45,.086,M_GREEN,85);
            barTumbler(things, at(-2.62,2.316,.177).mul(Xf.rotX(180)));
            barTumbler(things, at(-1.54,2.236,.164).mul(Xf.rotZ(88)));
        } else {
            empty(things,at(2.104,1.382,.174).mul(Xf.rotY(-23)),M_BROWN_E,29,false);
            chips(things,at(1.713,1.382,.175),.39,.075,M_GREEN,9);
            empty(things,at(1.369,1.828,.18).mul(Xf.rotZ(-90)),M_GREEN_E,31,false);
            empty(things,at(1.972,1.789,.182),M_GREEN_E,32,true);
        }
        for (int s : new int[]{-1, 1}) {
            double a = x + s * (w * .5 - .057);
            board(0, a, 1.703, .154, .086, 1.49, .284);
            board(1, a, 1.718, .303, .092, 1.45, .026);
            for (int j : new int[]{-1, 0, 1}) board(2, a + .022 * j, 1.706, .318, .011, 1.209, .007);
            for (int j : new int[]{-1, 1}) {
                board(1, a, 1.706 + j * .66, .3, .128, .096, .062);
                box(M_BRASS, a, 1.706 + j * .612, .318, .122, .007, .029);
            }
        }
    }

    private void sink() {
        // The opening goes through the worktop. A raised lip covers the cut edge.
        double x = -2.812;
        board(1, -3.251, .924, .26, .298, .072, .52);
        board(1, -1.821, .924, .26, 1.402, .072, .52);
        board(1, x, .924, .082, .58, .072, .164);
        board(1, x, .924, .487, .58, .072, .066);
        for (int s : new int[]{-1, 1}) {
            box(M_STEEL, x + s * .29, .931, .309, .024, .077, .308);
            box(M_STEEL, x, .931, .309 + s * .145, .556, .077, .019);
            double a = x + s * .1;
            rod(M_CHROME, a, .96, .13, a, 1.02, .13, .021);
            rod(M_CHROME, a - .05, 1.02, .13, a + .05, 1.02, .13, .011);
            box(s == 1 ? M_JRED : M_JACKET, a, 1.027, .13, .02, .016, .02);
        }
        box(M_WELL, x, .899, .309, .56, .01, .275);
        barLathe(things, 10, new double[][]{{0, .037},{.003, .031}}, at(x, .905, .26), barMat(M_IRON), true, false);
        // setTube sweeps in XZ, so turn its plane upright for the tap.
        setTube(things, at(x,0,0).mul(Xf.rotZ(90)), new double[][]{{.959,0,.12},{1.18,0,.12},{1.214,0,.14},
            {1.226,0,.175},{1.226,0,.238},{1.202,0,.27},{1.167,0,.27}}, .014, barMat(M_CHROME));
        empty(things,at(x+.12,.904,.347),M_BROWN,53,true);
        chips(things,at(x,.905,.324),.423,.112,M_BROWN_E,691);
        barPlate(things, at(-2.358, .96, .363));
        barTumbler(things,at(-2.291,1.00,.197).mul(Xf.rotY(-12)).mul(Xf.rotZ(-87)));
        chips(things,at(-1.631,.96,.315),.758,.26,M_GREEN_E,52);
        ring(things,at(-2.02,.96,.392),709);
    }

    private void lantern() {
        Xf f = at(1.52, .96, .37);
        barLathe(things, 14, new double[][]{{0,.088},{.023,.085},{.057,.07},{.083,.039},
            {.106,.039},{.118,.064}}, f, barMat(M_CANISTER), true, true);
        barLathe(things, 14, new double[][]{{.117,.052},{.159,.062},{.196,.062},
            {.258,.039},{.298,.036}}, f, barMat(M_LIT), false, false);
        barLathe(things, 14, new double[][]{{.29,.061},{.302,.069},{.328,.044},{.36,.042},
            {.371,.061},{.39,.015}}, f, barMat(M_IRON), true, true);
        barLathe(things, 14, new double[][]{{.34,.043},{.35,.043}}, f, barMat(M_BRASS), false, false);
        for (int s : new int[]{-1,1}) {
            setTube(things, f, new double[][]{{s * .047,.044,0},{s * .082,.068,0},{s * .085,.266,0},
                {s * .076,.304,0},{s * .035,.314,0}}, .009, barMat(M_CANISTER));
            setTube(things, f, new double[][]{{s * .034,.12,.044},{s * -.038,.227,.064},
                {s * -.038,.289,.036}}, .0027, barMat(M_BRASS));
        }
        setTube(things, f, new double[][]{{-.084,.28,0},{-.093,.402,.026},{-.055,.466,.044},
            {0,.484,.046},{.057,.469,.044},{.096,.4,.026},{.084,.28,0}}, .0035, barMat(M_IRON));
    }

    private void cabinet() {
        cupboard(-2.26, 2.28, 4, .428);
        cupboard(0, 2.24, 4, .262);
        cupboard(1.72, 1.2, 2, .428);
        board(1, 0, .924, .175, 2.24, .072, .35);
        board(1, 1.72, .924, .26, 1.2, .072, .52);
        sink();
        wing(-2.26, 2.28, true);
        wing(1.72, 1.2, false);
        lantern();
        // An ogee cornice and gilt lip all the way across both wings and the mirror.
        board(2, -.54, 2.463, .146, 5.72, .094, .292);
        board(1, -.54, 2.531, .156, 5.78, .063, .312);
        box(M_BRASS, -.54, 2.561, .298, 5.793, .012, .046);
        board(0, -.54, 2.599, .169, 5.82, .061, .338);
        barSheet(art, WALL, 2.004, 1.128, 0, 1.772, .095, 0, barCell(3, 3, 1146, 642));
        for (int s : new int[]{-1,1}) {
            board(0, 1.061 * s, 1.699, .105, .118, 1.51, .159);
            board(1, 0, 1.772 + s * .605, .084, 2.004, .082, .115);
            box(M_BRASS, 1.005 * s, 1.772, .135, .016, 1.142, .025);
            box(M_BRASS, 0, 1.772 + s * .564, .134, 1.998, .013, .022);
        }
        board(2, 0, 1.046, .075, 2.004, .164, .106);
        board(1, 0, 1.128, .111, 2.033, .045, .203);
        for (int j=0;j<7;j++) ring(things,at(-.63+.134*j,1.151,.153),807+j);
        empty(things,at(-.856,1.151,.157).mul(Xf.rotY(37)),M_GREEN_E,49,false);
        chips(things,at(.647,1.151,.162),.478,.018,M_GLASS,804);
        chips(things,at(.803,.96,.223),.233,.107,M_GLASS,813);
        barShot(things,at(-.37,.96,.284),false);
        barAshtray(things, at(.643, .96, .236), 2);
        for (int i = 0; i < 3; i++)
            barFlat(things, WALL, .214, .165, .165, .962 + i * .001, .229, 6 - 7 * i, barPic(i == 2 ? P_NOTE : P_NEWS));
        for (int i = 0; i < 2; i++) {
            Xf b = at(1.971, .96 + i * .042, .293).mul(Xf.rotY(i * 28 - 13));
            for (int s : new int[]{0, 1}) barBox(things, b, .298, .004, .218, 0, .002 + s * .038, 0, i == 1 ? M_SHADE : M_LEATHER);
            barBox(things, b, .292, .034, .21, 0, .021, 0, M_PAPER);
            barBox(things, b, .298, .042, .01, 0, .021, .105, i == 1 ? M_SHADE : M_LEATHER);
        }
        barFlat(things, WALL, .14, .11, 1.993, 1.046, .293, -15, barPic(P_NOTE));
        // A missing drawer and some of its contents.
        Xf drawer = at(-.433,.006,.874).mul(Xf.rotY(21));
        barBox(things,drawer,.505,.019,.283,0,.013,0,M_BARK);
        for (int side : new int[]{-1,1}) {
            barBox(things,drawer,.017,.106,.284,.244*side,.064,0,M_PLANK);
            barBox(things,drawer,.505,.122,.023,0,.066,.148*side,M_BAKELITE);
        }
        barFlat(things,drawer,.146,.11,-.068,.024,.002,19,barPic(P_NEWS));
        empty(things,at(-1.411,.045,.882).mul(Xf.rotY(35)).mul(Xf.rotZ(-90)),M_BROWN_E,57,false);
        chips(things,at(-1.758,.006,.918),.426,.524,M_BROWN_E,104);
    }

    private void crate(double x, double y, double z, double angle, boolean open) {
        Xf f = at(x, y, z).mul(Xf.rotY(angle));
        for (int s : new int[]{-1, 1}) {
            for (int i = 0; i < 3; i++) {
                double[] grain = barCell(12 + r.nextInt(512), 936, 462, 82);
                art.box(.596, .097, .019, f.mul(Xf.move(0, .051 + i * .109, .19 * s)), grain, grain);
                art.box(.019, .097, .36, f.mul(Xf.move(.288 * s, .051 + i * .109, 0)), grain, grain);
            }
            for (int j : new int[]{-1,1})
                barBox(things, f, .04, .329, .042, .256 * s, .1645, .156 * j, M_BARK);
            barBox(things, f, .028, .328, .402, .213 * s, .164, 0, M_WELL);
        }
        barBox(things, f, .57, .023, .368, 0, .016, 0, M_BARK);
        barSheet(art, f, .372, .208, 0, .165, .2015, 0, barCell(1667, 515, 378, 202));
        if (open) {
            chips(things,f.mul(Xf.move(0,.028,.022)),.336,.168,M_BROWN,47);
            if (y < .1) {
                barFlat(things,f,.206,.149,.046,.03,-.014,15,barPic(P_NEWS));
                return;
            }
            // A corner held down by one loose board, the rest hanging over the lip.
            double[][] yz = {{.122,.013},{.299,.133},{.335,.178},{.335,.207},{.31,.221},{.225,.222},{.152,.235}};
            for (int i=0;i<8;i++) {
                for (int j=1;j<yz.length;j++) {
                    things.quad(rag(f,yz,i,j-1),rag(f,yz,i+1,j-1),rag(f,yz,i+1,j),rag(f,yz,i,j),
                        barMat(i==1 ? M_RUST : M_WOOL));
                }
            }
            barBox(things,f.mul(Xf.move(.106,.35,.03)).mul(Xf.rotY(5)),.09,.025,.401,0,0,0,M_PLANK);
        } else {
            for (int i = 0; i < 4; i++) {
                double[] grain = barCell(78 + r.nextInt(460), 938, 547, 73);
                art.box(.598, .021, .097, f.mul(Xf.move(0, .339, .1 * (i - 1.5))), grain, grain);
            }
        }
    }

    private double[] rag(Xf f, double[][] yz, int i, int j) {
        double wave = Math.sin(i*2.5+j*.35);
        return f.point(.014+i*.027,yz[j][0]+(j==6?.034:.005)*wave,yz[j][1]+.008*wave);
    }

    private void stores() {
        // The Friday show never happened. Erased prices and the owner's chalk
        // sitting on the sill where it was put down.
        double x = -4.121;
        board(0, x, 1.683, .073, .956, 1.274, .055);
        barSheet(art, WALL, .861, 1.198, x, 1.683, .103, 0, barCell(1156, 4, 504, 712));
        for (int s : new int[]{-1, 1}) {
            board(3, x + s * .451, 1.683, .108, .046, 1.294, .032);
            board(3, x, 1.683 + s * .622, .106, .858, .05, .033);
        }
        board(1, x, 1.039, .124, .96, .032, .153);
        rod(M_FOAM, -4.32, 1.062, .176, -4.23, 1.062, .165, .006);
        box(M_IRON, -3.882, 1.074, .161, .125, .037, .058);
        crate(-5.362, .004, .301, 3, false);
        crate(-5.306, .354, .29, -7, true);
        crate(-4.691, .004, .277, 1, true);
        empty(things,at(-4.666,.045,.692).mul(Xf.rotY(23)).mul(Xf.rotZ(90)),M_GREEN_E,22,false);
        chips(things,at(-4.959,.006,.728),.589,.294,M_GREEN,1048);
        // Copper runs to a stopcock and out above the ceiling.
        for (int j = 0; j < 2; j++) {
            double a = -5.587 + j * .119;
            rod(M_COPPER, a, .043, .063, a, 3.19, .063, .017);
            for (double y : new double[]{1.316, 1.802, 2.894})
                rod(M_RUST, a, y, .063, a, y + .091, .063, .026);
        }
        for (double y : new double[]{1.673, 2.556}) box(M_IRON, -5.527, y, .045, .232, .029, .094);
        rod(M_IRON, -5.468, 1.821, .063, -5.468, 1.821, .165, .018);
        for (int i = 0; i < 12; i++) {
            double a = i * Math.PI / 6, b = a + Math.PI / 6;
            double vx = -5.468 + .082 * Math.cos(a), vy = 1.821 + .082 * Math.sin(a);
            rod(M_CANISTER, vx, vy, .165, -5.468 + .082 * Math.cos(b), 1.821 + .082 * Math.sin(b), .165, .011);
            if (i % 3 == 0) rod(M_CANISTER, -5.468, 1.821, .165, vx, vy, .165, .008);
        }
    }

    private void door() {
        double x = 3.456;
        board(2, x, 1.111, .049, 1.192, 2.216, .097);
        board(4, x, 1.074, .093, .99, 2.117, .033);
        for (int sign : new int[]{-1,1}) {
            board(0, x + sign * .556, 1.086, .091, .101, 2.172, .093);
            board(3, x + sign * .509, 1.083, .137, .013, 2.166, .012);
            board(4, x + sign * .434, 1.074, .119, .12, 2.12, .028);
        }
        board(0, x, 2.197, .109, 1.274, .115, .085);
        board(1, x, 2.273, .121, 1.312, .037, .111);
        for (double y : new double[]{.095, .888, 2.062})
            board(4, x, y, .118, .745, .143, .027);
        for (double y : new double[]{.218, 1.81}) {
            rod(M_RUST, x - .5, y, .146, x - .5, y + .149, .146, .013);
            box(M_IRON, x - .442, y + .075, .14, .114, .044, .014);
        }
        box(M_BRASS, x, 1.573, .119, .428, .146, .017);
        barSheet(art, WALL, .415, .135, x, 1.573, .129, 0, barCell(1667, 3, 378, 122));
        box(M_IRON, x + .426, .979, .14, .058, .152, .014);
        rod(M_BRASS, x + .426, 1.018, .148, x + .426, 1.018, .186, .024);
        box(M_BLACK, x + .426, .943, .15, .009, .019, .004);
        // Hasp and hanging padlock.
        box(M_RUST, x + .461, 1.214, .146, .226, .049, .016);
        for (int s : new int[]{-1,1}) {
            rod(M_TIN, x + .461 + s * .093, 1.214, .154, x + .461 + s * .093, 1.214, .162, .007);
            rod(M_TIN, x + .528 + s * .019, 1.19, .168, x + .528 + s * .019, 1.234, .168, .006);
        }
        rod(M_TIN, x + .509, 1.234, .168, x + .547, 1.234, .168, .006);
        box(M_BRASS, x + .528, 1.171, .166, .066, .053, .031);
        box(M_BLACK, x + .528, 1.17, .183, .012, .018, .004);
        // Dusty fuse box. The porcelain switches are on a recessed backplate.
        double p = 4.898;
        for (int s : new int[]{-1,1}) {
            rod(M_METAL, p + s * .123, 1.869, .064, p + s * .123, 3.196, .064, .018);
            for (int j = 0; j < 3; j++) box(M_IRON, p + s * .123, 2.087 + j * .441, .044, .071, .024, .088);
        }
        box(M_SHADE, p, 1.617, .073, .514, .675, .112);
        box(M_WELL, p, 1.615, .136, .475, .636, .024);
        box(M_IRON, p, 1.682, .148, .235, .356, .006);
        for (int i = 0; i < 4; i++) for (int s : new int[]{-1,1}) {
            double y = 1.559 + i * .081;
            rod(M_PLATE, p + s * .065, y, .149, p + s * .065, y, .167, .027);
            rod(i == 2 ? M_CANISTER : M_BRASS, p + s * .065, y, .166, p + s * .065, y, .178, .012);
        }
        barSheet(things, WALL, .219, .103, p, 1.414, .151, -3, barPic(P_NEWS));
        // Last mop-up abandoned halfway. A bucket with a rolled edge, the bent
        // handle and a long-handled broom propped almost upright against the wall.
        Xf bucket = at(5.439, .004, .248);
        barLathe(things, 16, new double[][]{{0,.122},{.27,.155},{.277,.16},{.285,.153},{.285,.149},
            {.017,.117}}, bucket, barMat(M_STEEL), false, true);
        barLathe(things, 16, new double[][]{{.013,.115},{.046,.118}}, bucket, barMat(M_GLOVE), true, false);
        setTube(things, bucket, new double[][]{{-.153,.238,0},{-.162,.186,.061},{-.124,.11,.095},
            {-.08,.078,.115},{.08,.078,.115},{.124,.11,.095},{.162,.186,.061},{.153,.238,0}}, .004, barMat(M_IRON));
        rod(M_BARK, 4.983, .183, .274, 5.32, 1.683, .029, .017);
        for (int i = 0; i < 17; i++)
            barLimb(things, WALL, new double[]{4.982 + .011 * (i - 8), .009, .302 + r.nextDouble() * .025},
                new double[]{4.984 + .0021 * (i - 8), .244, .264}, .018, .012, barMat(i % 3 == 0 ? M_CUT : M_CARDBOARD));
        box(M_LEATHER, 4.981, .178, .281, .11, .049, .051);
    }
}

