import java.awt.BasicStroke;
import java.awt.Color;
import java.awt.Font;
import java.awt.Graphics2D;
import java.awt.RenderingHints;
import java.awt.geom.Path2D;
import java.awt.image.BufferedImage;
import java.io.IOException;
import java.util.Random;

/**
 * Two walls outside the original view, December 13, author. Distances are
 * metres. In each wall's frame +x is to the right, +z comes out into the room.
 * Batch by atlas, even for the little objects on the furniture.
 */
final class BarSides extends MenuGen {
    private static final Color CREAM = new Color(217, 198, 155), OCHRE = new Color(187, 131, 61),
        RED = new Color(139, 43, 30), INK = new Color(43, 34, 30), GREEN = new Color(37, 74, 62);

    static void build() throws IOException {
        pictures();
        Mesh m = new Mesh(), art = new Mesh();
        Xf left = Xf.move(BAR_X0, 0, 0).mul(Xf.rotY(90)), right = Xf.move(BAR_X1, 0, 0).mul(Xf.rotY(-90));
        panels(m, art, left, -3.64);
        panels(m, art, right, -7.64);
        darts(m, art, left.mul(Xf.move(-1.49, 1.73, 0)));
        cabinet(m, art, left.mul(Xf.move(4.75, 0, 0)));
        board(m, art, left.mul(Xf.move(2.15, 1.88, 0)).mul(Xf.rotZ(-7.3)), 1.64, .68, 1280, 512, 768, 320);
        utility(m, left.mul(Xf.move(.53, 0, 0)));
        coats(m, art, right.mul(Xf.move(-5.35, 0, 0)));
        radiator(m, right.mul(Xf.move(-2.62, 0, 0)));
        board(m, art, right.mul(Xf.move(-2.62, 1.88, 0)).mul(Xf.rotZ(.8)), 1.81, .80, 768, 0, 1024, 448);
        phone(m, art, right.mul(Xf.move(1.11, 0, 0)));
        notices(m, art, right);
        grille(m, right.mul(Xf.move(2.82, 2.45, .012)));
        grille(m, left.mul(Xf.move(6.88, 2.45, .012)));
        barFinish(m, "bar_sides");
        barFinish(art, "bar_sides_art");
    }

    // The local lager and the whiskey already on the bar. The printed signs
    // have had decades on the wall. Pitting is heaviest round the bent hems.
    private static void title(Graphics2D g, String s, int x, int y, int width, int size, String family, int style, Color c) {
        Graphics2D p = (Graphics2D) g.create();
        p.setColor(c);
        p.setFont(new Font(family, style, size));
        int w = p.getFontMetrics().stringWidth(s);
        p.translate(x, y);
        p.scale((double) width / w, 1);
        p.drawString(s, -w / 2, 0);
        p.dispose();
    }

    private static void line(Graphics2D g, int x1, int y1, int x2, int y2, int weight, Color c) {
        g.setColor(c);
        g.setStroke(new BasicStroke(weight, BasicStroke.CAP_ROUND, BasicStroke.JOIN_ROUND));
        g.drawLine(x1, y1, x2, y2);
    }

    private static void edge(Graphics2D g, int w, int h, int margin, int weight, Color c) {
        g.setColor(c);
        g.setStroke(new BasicStroke(weight));
        g.drawRoundRect(margin, margin, w - 2 * margin, h - 2 * margin, margin, margin);
    }

    private static void wear(Graphics2D g, int w, int h, Random r) {
        for (int i = 0; i < 2500; i++) {
            int x = r.nextInt(w), y = r.nextInt(h);
            if (i < 1700) {
                int d = (int) (Math.pow(r.nextDouble(), 4) * 55);
                switch (i % 4) {
                    case 0 -> x = d;
                    case 1 -> y = d;
                    case 2 -> x = w - d;
                    case 3 -> y = h - d;
                }
            }
            int a = 1 + r.nextInt(8);
            g.setColor(new Color(80, 48, 21, 100 + r.nextInt(156)));
            g.fillOval(x - a, y - a/2, a + r.nextInt(6), a);
            g.setColor(new Color(22, 18, 12, 150));
            g.fillOval(x - a, y - a/2, a/2 + 1, a/2 + 1);
        }
        for (int i = 0; i < 100; ++i) {
            int x = r.nextInt(w), y = r.nextInt(h);
            line(g, x, y, x + r.nextInt(140) - 70, y + r.nextInt(44) - 22, 1, new Color(246, 202, 158, 70));
        }
    }

    private static void lager(Graphics2D g) {
        g.setColor(GREEN);
        g.fillRect(0, 0, 1024, 448);
        edge(g, 1024, 448, 9, 6, OCHRE);
        edge(g, 1024, 448, 21, 2, CREAM);
        edge(g, 1024, 448, 28, 1, CREAM);
        for (int hand : new int[] {-1, 1}) {
            Graphics2D p = (Graphics2D) g.create();
            p.translate(512, 0);
            p.scale(hand, 1);
            // Engraved barley ears, with a second smaller stalk.
            for (int j = 0; j < 2; j++) {
                p.translate(0, j * 64);
                p.rotate(.12 * j);
                for (int i = 0; i < 10; ++i) {
                    int x = 340 + 11 * i, y = 316 - 20 * i - i*i/2;
                    line(p, x - 11, y + 22 + i, x, y, 3, OCHRE);
                    for (int k : new int[] {-1, 1}) {
                        line(p, x, y, x + 7 + 16*k, y - 14 + k * 7, 9, OCHRE);
                        line(p, x, y, x + 16 + 21*k, y - 40 + k * 11, 2, OCHRE);
                    }
                }
            }
            p.dispose();
        }
        title(g, "B R E W E D   &   B O T T L E D", 512, 78, 340, 26, "SansSerif", 1, CREAM);
        title(g, "KNOX", 517, 246, 640, 193, "Serif", 1, INK);
        title(g, "KNOX", 512, 239, 640, 193, "Serif", 1, CREAM);
        g.setColor(RED);
        g.fillPolygon(new int[] {116, 908, 864, 908, 116, 160}, new int[] {264, 264, 311, 358, 358, 311}, 6);
        for (int y : new int[] {271, 350}) line(g, 144, y, 880, y, 2, OCHRE);
        title(g, "L A G E R", 512, 336, 457, 69, "Serif", 1, CREAM);
        title(g, "ON TAP    *    KNOX COUNTY, KY", 512, 397, 413, 27, "SansSerif", 1, CREAM);
        wear(g, 1024, 448, new Random(139));
        g.dispose();
    }

    private static void whiskey(Graphics2D g) {
        g.setColor(new Color(68, 32, 24));
        g.fillRect(0, 0, 768, 320);
        edge(g, 768, 320, 9, 4, OCHRE);
        edge(g, 768, 320, 20, 1, CREAM);
        // The small white engraving of a racer's head on a wax seal.
        g.setColor(OCHRE);
        g.fillOval(34, 48, 222, 222);
        g.setColor(RED);
        g.fillOval(41, 55, 208, 208);
        g.setColor(CREAM);
        Path2D.Double horse = new Path2D.Double();
        horse.moveTo(77, 222);
        horse.curveTo(80, 154, 83, 120, 139, 106);
        horse.lineTo(140, 81); horse.lineTo(153, 98); horse.lineTo(166, 86);
        horse.lineTo(164, 111); horse.lineTo(214, 159); horse.lineTo(204, 175);
        horse.lineTo(166, 154); horse.lineTo(148, 157);
        horse.curveTo(152, 187, 163, 205, 182, 222);
        horse.closePath();
        g.fill(horse);
        g.setColor(INK);
        g.fillOval(159, 122, 7, 5);
        for (int i = 0; i < 6; i++) line(g, 94-i*4, 156+i*9, 130-i*4, 116+i*10, 3, RED);
        line(g, 144, 107, 141, 146, 3, RED);
        line(g, 142, 144, 191, 166, 3, RED);
        line(g, 185, 164, 201, 145, 3, RED);
        title(g, "OLD", 500, 101, 144, 68, "Serif", 1, OCHRE);
        for (int i : new int[] {0, 303}) line(g, 294+i, 79, 402+i, 79, 2, OCHRE);
        title(g, "KENTUCKY", 500, 192, 458, 93, "Serif", 1, CREAM);
        title(g, "Straight Whiskey", 500, 252, 315, 47, "Serif", 2, OCHRE);
        wear(g, 768, 320, new Random(192));
        g.dispose();
    }

    private static void league(Graphics2D g) {
        g.setColor(new Color(32, 30, 27));
        g.fillRect(0, 0, 512, 512);
        int[] scores = {20, 1, 18, 4, 13, 6, 10, 15, 2, 17, 3, 19, 7, 16, 8, 11, 14, 9, 12, 5};
        for (int i = 0; i < 20; i++) {
            Graphics2D p = (Graphics2D) g.create();
            p.translate(256, 256);
            p.rotate(i * Math.PI / 10);
            title(p, "" + scores[i], 0, -209, scores[i] < 10 ? 16 : 33, 30, "SansSerif", 0, CREAM);
            int k = 0;
            for (int r : new int[] {193, 184, 121, 112}) {
                p.setColor((k++ % 2 == 0) ? (i%2 == 0 ? RED : GREEN) : (i%2 == 0 ? INK : CREAM));
                p.fillArc(-r, -r, 2*r, 2*r, 81, 18);
            }
            line(p, 0, 0, 30, -191, 1, new Color(138, 119, 89));
            p.dispose();
        }
        g.setColor(GREEN);
        g.fillOval(238, 238, 36, 36);
        g.setColor(RED);
        g.fillOval(249, 249, 14, 14);
        g.setColor(new Color(146, 133, 116));
        g.setStroke(new BasicStroke(1));
        for (int r : new int[] {7, 18, 112, 121, 184, 193}) g.drawOval(256-r, 256-r, 2*r, 2*r);
        Random r = new Random(813);
        for (int i = 0; i < 3600; ++i) {
            double a = 2 * Math.PI * r.nextDouble(), radius = Math.pow(r.nextDouble(), .65)*199;
            g.setColor(new Color(30, 26, 19, r.nextInt(150)));
            g.fillOval(256 + (int)(Math.sin(a)*radius), 256 + (int)(Math.cos(a)*radius), 3, 3);
        }
        g.dispose();
    }

    private static void chalk(Graphics2D g) {
        Random r = new Random(742);
        g.setColor(new Color(37, 51, 45));
        g.fillRect(0, 0, 256, 512);
        for (int i = 0; i < 650; i++) {
            int y = r.nextInt(512), x = r.nextInt(256);
            line(g, x, y, x + r.nextInt(98)-50, y+6, 2+r.nextInt(12), new Color(134, 139, 133, 9));
        }
        title(g, "501", 128, 65, 102, 52, "Serif", 2, CREAM);
        line(g, 123, 86, 126, 486, 2, CREAM);
        line(g, 16, 148, 243, 145, 2, CREAM);
        for (int i = 0; i < 2; i++) {
            int x = 63 + i * 125;
            title(g, i == 0 ? "J." : "W.", x, 127, 72, 39, "Serif", 2, CREAM);
            int total = 501;
            int[][] match = {{85,72,48,100,64,78,32},{64,60,78,90,57,90,40}};
            for (int row = 0; row < 7; row++) {
                int y = 195 + row*43;
                int dx = x - 5 + r.nextInt(10);
                total -= match[i][row];
                title(g, "" + total, dx, y, 56, 33, "Serif", 2, CREAM);
                if (row < 6) line(g, dx - 33, y - 16, dx + 36, y-11, 2, CREAM);
            }
        }
        g.setColor(CREAM);
        g.drawOval(113,465,28,28);
        g.drawRoundRect(121,455,12,10,3,3);
        g.drawRoundRect(121,493,12,10,3,3);
        line(g,127,480,127,471,2,CREAM);
        line(g,127,480,134,478,2,CREAM);
        g.dispose();
    }

    private static void map(Graphics2D g) {
        Random r = new Random(118);
        g.setColor(new Color(187, 167, 127));
        g.fillRect(0, 0, 768, 512);
        // A folded highway map. Woodland, hills, the river, and somebody's
        // pencil line leading away from town, pinned string over the ink.
        for (int i = 0; i < 100; ++i) {
            int x = r.nextInt(768), y = r.nextInt(512);
            int layers = r.nextInt(6) + 2;
            for (int j = 0; j < layers; ++j) {
                int w = 12 + j * 14, h = 5 + j*9;
                g.setColor(new Color(74, 94, 60, 33));
                g.fillOval(x-w, y-h, w*2, h*2);
                g.setColor(new Color(76, 80, 50, 67));
                g.drawOval(x-w, y-h, w*2, h*2);
            }
        }
        for (int i = 0; i < 30; ++i) {
            int x = r.nextInt(768), y = r.nextInt(512);
            for (int j = 0; j < 30; j++) {
                int dx = x + r.nextInt(55)-23, dy = y+r.nextInt(27);
                line(g, x, y, dx, dy, 3, i%3 == 0 ? CREAM : new Color(142, 116, 81));
                x = dx; y = dy;
            }
        }
        int[] xx = {0, 130, 286, 343, 363, 450, 490, 581, 692, 770}, yy = {415, 338, 386, 318, 271, 216, 138, 102, 112, 38};
        for (int pass = 0; pass < 3; pass++) {
            g.setStroke(new BasicStroke(24-pass*4, BasicStroke.CAP_ROUND, BasicStroke.JOIN_ROUND));
            g.setColor(new Color(101, 125, 125));
            g.drawPolyline(new int[] {-1, 90, 133, 233, 282, 329, 397, 471, 532, 565, 634, 764, 790},
                new int[] {26, 52, 124, 170, 186, 168, 112, 94, 110, 67, 47, 21, 12}, 13);
            g.setColor(pass == 0 ? INK : pass == 1 ? CREAM : RED);
            g.setStroke(new BasicStroke(pass == 0 ? 8 : pass == 1 ? 6 : 3));
            g.drawPolyline(xx, yy, xx.length);
        }
        for (int i : new int[] {1, 3, 7}) {
            int x = xx[i], y = yy[i];
            g.setColor(INK);
            g.fillOval(x-5,y-5,10,10);
            g.setColor(CREAM);
            g.fillRect(x-48,y+8,96,23);
            title(g, i == 1 ? "ROSEWOOD" : i == 3 ? "MULDRAUGH" : "WEST POINT", x, y+24, 84, 15, "SansSerif", 1, INK);
            g.setColor(RED);
            g.drawOval(x-39, y-17, 77, 32);
        }
        g.setColor(CREAM);
        g.fillRect(24, 26, 226, 82);
        title(g, "KNOX", 137, 71, 182, 44, "Serif", 1, INK);
        title(g, "C O U N T Y    R O A D S", 137, 93, 185, 15, "SansSerif", 1, RED);
        for (int x = 128; x < 768; x += 128) {
            line(g, x, 0, x, 512, 3, new Color(240, 233, 191, 130));
            line(g, x+2, 0, x+2, 512, 2, new Color(43, 30, 23, 105));
        }
        line(g, 0, 256, 768, 256, 3, new Color(242, 224, 204, 99));
        edge(g, 768, 512, 10, 2, INK);
        g.dispose();
    }

    private static void paper(Graphics2D g) {
        g.setColor(new Color(41, 71, 102));
        g.fillRect(0, 0, 256, 512);
        edge(g, 256, 201, 6, 4, CREAM);
        title(g, "PHONE", 128, 82, 208, 68, "SansSerif", 1, CREAM);
        title(g, "25", 88, 163, 99, 82, "SansSerif", 1, CREAM);
        title(g, "c", 176, 152, 36, 74, "SansSerif", 1, CREAM);
        line(g, 181, 108, 167, 169, 4, CREAM);
        g.setColor(CREAM);
        g.fillRect(0, 207, 256, 305);
        title(g, "Local Calls", 128, 248, 200, 39, "Serif", 1, INK);
        title(g, "1.  Lift receiver", 99, 281, 145, 22, "SansSerif", 0, INK);
        title(g, "2.  Deposit coin", 101, 307, 151, 22, "SansSerif", 0, INK);
        title(g, "3.  Dial number", 98, 333, 143, 22, "SansSerif", 0, INK);
        line(g, 18, 355, 238, 355, 2, RED);
        title(g, "EMERGENCY", 128, 405, 210, 41, "SansSerif", 1, RED);
        title(g, "911", 128, 477, 125, 62, "SansSerif", 1, RED);
        g.dispose();
    }

    private static void notes(Graphics2D g) {
        g.setColor(new Color(183, 166, 114));
        g.fillRect(0, 0, 768, 192);
        title(g, "Mom, if you see this", 141, 47, 244, 27, "Serif", 2, INK);
        title(g, "we went north.", 115, 93, 197, 33, "Serif", 2, INK);
        title(g, "- Ellie", 200, 150, 94, 29, "Serif", 2, INK);
        g.setColor(new Color(25, 50, 44));
        g.fillRect(300, 0, 468, 192);
        title(g, "D A R T S", 534, 77, 319, 71, "Serif", 1, OCHRE);
        title(g, "THURSDAYS   /   8 PM", 534, 146, 365, 41, "SansSerif", 1, CREAM);
        line(g, 365, 98, 705, 98, 2, OCHRE);
        g.dispose();
    }

    private static void keys(Graphics2D g) {
        g.setColor(new Color(175, 172, 158));
        g.fillRect(0, 0, 768, 64);
        for (int i = 0; i < 12; ++i) {
            title(g, "123456789*0#".substring(i,i+1), i*64+32, 46, 27, 38, "SansSerif", 1, INK);
        }
        g.setColor(new Color(185, 172, 148));
        g.fillRect(768, 0, 256, 64);
        title(g, "NO TONE!", 896, 51, 228, 51, "Serif", 3, RED);
        g.dispose();
    }

    private static void lost(Graphics2D g) {
        g.setColor(new Color(201, 188, 156));
        g.fillRect(0,0,256,320);
        title(g,"LOST DOG",128,48,222,48,"SansSerif",1,RED);
        Graphics2D p = (Graphics2D)g.create(18,57,220,170);
        Random seed = new Random(558);
        p.setColor(new Color(134,126,108));
        p.fillRect(0,0,220,170);
        for (int i=0;i<320;i++) {
            int x = seed.nextInt(220), y = seed.nextInt(170);
            p.setColor(i%2==0 ? new Color(217,207,172,73) : new Color(82,71,63,52));
            int size = 1 + seed.nextInt(16);
            p.fillOval(x,y,size,size);
        }
        // A two-colour collie on the family's photocopy.
        p.rotate(-.108,110,110);
        Color white = new Color(202,194,163);
        p.setColor(INK);
        p.fillOval(36,126,153,154);
        p.setColor(white);
        p.fillOval(60,106,108,158);
        p.setColor(INK);
        p.fillOval(46,27,128,112);
        for (int s : new int[] {-1,1}) {
            Graphics2D a=(Graphics2D)p.create();
            a.translate(110,0);
            a.scale(s,1);
            a.setColor(INK);
            a.fillPolygon(new int[] {18,51,78,69,55,33},new int[] {39,4,43,83,68,64},6);
            a.setColor(new Color(78,66,54));
            a.fillPolygon(new int[] {33,48,64,61}, new int[] {36,19,46,57},4);
            for (int i=0;i<20;i++) {
                int y = 44+i*4;
                line(a,42,y,58+seed.nextInt(17),y+seed.nextInt(13),3,INK);
            }
            a.setColor(new Color(144,125,94));
            a.fillOval(17,63,18,8);
            a.setColor(Color.BLACK);
            a.fillOval(16,71,20,16);
            a.setColor(new Color(170,141,108));
            a.fillOval(19,74,13,12);
            a.setColor(INK);
            a.fillOval(21,74,9,10);
            a.setColor(white);
            a.fillOval(24,75,4,4);
            a.dispose();
        }
        p.setColor(white);
        p.fillPolygon(new int[] {89,114,106,116,132,90,103,101}, new int[] {28,28,47,62,107,105,66,50},8);
        p.setColor(INK);
        p.fillOval(79,98,62,56);
        p.setColor(new Color(149,100,81));
        p.fillRoundRect(97,133,26,31,20,17);
        line(p,110,138,110,153,1,INK);
        p.setColor(white);
        p.fillOval(74,95,41,38);
        p.fillOval(105,95,41,38);
        p.setColor(INK);
        p.fillRoundRect(95,99,30,17,14,12);
        p.fillPolygon(new int[] {95,125,110},new int[] {107,107,124},3);
        line(p,101,103,112,103,2,new Color(144,125,94));
        p.dispose();
        title(g,"BUDDY",128,257,157,33,"Serif",1,INK);
        title(g,"WHISTLE TWICE",128,279,166,16,"SansSerif",1,RED);
        title(g,"PLEASE CALL 555-0148",128,302,212,19,"SansSerif",1,INK);
        g.dispose();
    }

    private static void gig(Graphics2D g) {
        g.setColor(new Color(168,153,115));
        g.fillRect(0,0,256,192);
        Graphics2D stub = (Graphics2D)g.create(0,0,32,144);
        stub.rotate(-Math.PI/2);
        title(stub,"555-0148",-72,24,122,23,"SansSerif",1,INK);
        stub.dispose();
        g.setColor(new Color(116,44,33));
        g.fillRect(32,0,224,192);
        title(g,"ONE NIGHT ONLY",144,26,173,16,"SansSerif",1,CREAM);
        title(g,"RIVER",144,83,188,65,"Serif",1,CREAM);
        title(g,"BLUES",144,137,188,65,"Serif",1,CREAM);
        line(g,49,148,239,148,2,CREAM);
        title(g,"JULY 16    *    9 PM",144,174,171,20,"SansSerif",1,CREAM);
        g.dispose();
    }

    private static void pictures() throws IOException {
        BufferedImage sheet = new BufferedImage(BA, BA, BufferedImage.TYPE_INT_RGB);
        Graphics2D g = sheet.createGraphics();
        g.setRenderingHint(RenderingHints.KEY_ANTIALIASING, RenderingHints.VALUE_ANTIALIAS_ON);
        g.setRenderingHint(RenderingHints.KEY_TEXT_ANTIALIASING, RenderingHints.VALUE_TEXT_ANTIALIAS_ON);
        league((Graphics2D)g.create(0, 0, 512, 512));
        chalk((Graphics2D)g.create(512, 0, 256, 512));
        lager((Graphics2D)g.create(768, 0, 1024, 448));
        keys((Graphics2D)g.create(768, 448, 1024, 64));
        whiskey((Graphics2D)g.create(1280, 512, 768, 320));
        paper((Graphics2D)g.create(1792, 0, 256, 512));
        map((Graphics2D)g.create(0, 512, 768, 512));
        lost((Graphics2D)g.create(1024, 512, 256, 320));
        gig((Graphics2D)g.create(1024, 832, 256, 192));
        notes((Graphics2D)g.create(1280, 832, 768, 192));
        // Water reached the map and the posters from the top edge. A thin
        // brown tide line follows each fold without hiding the pencil marks.
        Random leak = new Random(924);
        for (int[] rect : new int[][]{{0,512,768,512},{1024,512,256,320},{1280,832,300,192},{1792,207,256,305}}) {
            Graphics2D p = (Graphics2D)g.create(rect[0],rect[1],rect[2],rect[3]);
            int w = rect[2], h = rect[3];
            for (int j=0;j<12;j++) {
                int x = leak.nextInt(w), d = 14 + leak.nextInt(w/4);
                int l = d + leak.nextInt(h/4);
                p.setColor(new Color(91,62,32,28));
                p.fillOval(x-d/2,-l/2,d,l);
                p.setColor(new Color(83,48,21,72));
                p.drawOval(x-d/2,-l/2,d,l);
            }
            p.dispose();
        }
        g.dispose();
        Random r = new Random(444);
        for (int y = 0; y < BA / 2; y++) {
            for (int x = 0; x < BA; x++) {
                int rgb = sheet.getRGB(x, y);
                if (x >= 768 && x < 1024 && y >= 512) {
                    double u = x + 7 * fbm(x / 86., y / 95., 64, 820, 3);
                    double k = .64 + .40 * fbm(u/12., y/122., 64, 821, 4) + .27 * fbm(u/3., y/48., 64, 822, 3)
                        + .055 * Math.cos(u*2.7 + fbm(u/9, y/72., 64, 823, 2));
                    double damp = smooth(.37,.79,fbm(x*.042,y*.017,64,978,5))*smooth(600,964,y);
                    double deposit = 25*smooth(.51,.68,damp)*(1-smooth(.68,.77,damp));
                    k *= 1-.69*damp;
                    rgb = new Color((int)(111*k+deposit), (int)(70*k+deposit), (int)(41*k+deposit)).getRGB();
                }
                double k = .76 + .2*fbm(x / 64., y / 64., 64, 872, 3) + .17*r.nextDouble();
                int col = ((int)((rgb>>16&255)*k)<<16) | ((int)((rgb>>8&255)*k)<<8) | (int)((rgb&255)*k);
                sheet.setRGB(x, y, col);
                sheet.setRGB(x, BA-1-y, col);
            }
        }
        save(sheet, "textures/knoxmenu/bar_sides_art.png");
    }

    // The moulding meets the room's existing lower and upper rails.
    private static void panels(Mesh m, Mesh art, Xf at, double first) {
        Random r = new Random(36213);
        for (int i = 0; i < 16; ++i) {
            Xf f = at.mul(Xf.move(first + .3525 + i*.705, .53, 0));
            int u = 772 + r.nextInt(56), v = 516 + r.nextInt(100);
            double[] wood = barCell(u, v, 192, 396);
            art.box(.699, .814, .017, f.mul(Xf.move(0, 0, .009)), wood, wood);
            boolean stripped = first < -5 ? i==5 || i==10 : i==3 || i==8;
            if (stripped) {
                barBox(m,f,.568,.692,.008,0,0,.022,M_DARK);
                for (int j=0;j<4;j++) {
                    if (j==1) continue;
                    Xf slat = f.mul(Xf.move(-.209+.139*j,0,.031)).mul(Xf.rotZ(j==0 ? -1.7 : .4));
                    art.box(.132,.689,.011,slat,wood,wood);
                }
                for (int j=0;j<7;j++) {
                    double h = .073 + .117*Math.sin(j+5)*Math.sin(j+5);
                    barBox(m,f,.018,h,.008,-.129+j*.019,-.345+h*.5,.029,M_PLANK);
                }
            } else art.box(.568, .692, .012, f.mul(Xf.move(0, 0, .023)), wood, wood);
            barBox(m, f, .042, .82, .038, -.329, 0, .023, M_BAKELITE);
            for (double hand : new double[] {-1, 1}) {
                barBox(m, f, .015, .70, .024, .289*hand, 0, .024, M_DARK);
                barBox(m, f, .59, .014, .022, 0, .354*hand, .024, M_DARK);
            }
        }
        // Short corbels below the exposed ends of the beams.
        int sign = first < -5 ? -1 : 1;
        for (double x : new double[] {6.2, 3.6, 1, -1.6}) {
            Xf f = at.mul(Xf.move(x*sign, BAR_H - .24, 0));
            barBox(m, f, .202, .465, .078, 0, -.233, .04, M_DARK);
            barBox(m, f, .23, .056, .438, 0, -.028, .219, M_BAKELITE);
            barBox(m, f.mul(Xf.move(0,-.214,.196)).mul(Xf.rotX(45)), .142, .446, .108, 0,0,0, M_BARK);
            stud(m, f, 0, -.401, .08, .016, M_IRON);
        }
    }

    private static void stud(Mesh m, Xf f, double x, double y, double z, double r, int material) {
        barLathe(m, 8, new double[][] {{0, r}, {.005, r*.8}},
            f.mul(Xf.move(x,y,z)).mul(Xf.rotX(90)), barMat(material), true, false);
    }

    private static void board(Mesh m, Mesh art, Xf f, double w, double h, int u, int v, int width, int height) {
        barBox(m, f, w+.016, h+.016, .025, 0, 0, .013, M_BAKELITE);
        barSheet(art, f, w, h, 0, 0, .026, 0, barCell(u,v,width,height));
        for (int i : new int[] {-1, 1}) {
            barBox(m, f, w, .011, .018, 0, h*i*.5, .020, M_RUST);
            barBox(m, f, .011, h, .018, w*i*.5, 0, .020, M_RUST);
            for (int j : new int[] {-1, 1}) stud(m, f, (w*.5-.028)*i, (h*.5-.028)*j, .026, .007, M_IRON);
        }
    }

    private static void darts(Mesh m, Mesh art, Xf f) {
        board(m, art, f.mul(Xf.move(0,.563,0)), .76, .311, 1580, 832, 468, 192);
        for (int i = -1; i < 2; i++) {
            double x = i*.603, w = i == 0 ? .771 : .435;
            Xf p = f.mul(Xf.move(x,0,0));
            double[] grain = barCell(779 + (1+i)*12, 520, 213, 480);
            art.box(w, .772, .044, p.mul(Xf.move(0,0,.033)), grain, grain);
            for (int j : new int[] {-1, 1}) {
                barBox(m,p,w, .038,.056,0, j*.36, .068, M_DARK);
                barBox(m,p,.022, .68,.055,j*(w*.5-.016), 0,.069, M_DARK);
                if (i != 0) {
                    barBox(m,p,.092,.03,.008,-i*.214,.28*j,.101, M_BRASS);
                    stud(m,p,-i*.187,.28*j,.105,.006,M_IRON);
                }
            }
        }
        barSheet(art, f, .342, .634, .601, 0, .056, 0, barCell(512,0,256,512));
        barSheet(m, f, .288, .216, -.601, .141, .057, -6.5, barPic(P_NEWS));
        stud(m, f, -.602, .227, .057, .008, M_JRED);
        barBox(m, f, .33,.072,.012,-.601,-.055,.061,M_BRASS);
        for (int i = 0; i < 3; i++) {
            barBox(m, f, .236-i*.044,.004,.002,-.601,-.03-i*.024,.068,M_IRON);
        }
        barBox(m, f, .84,.025,.146,0,-.385,.106,M_BAKELITE);
        barBox(m, f, .048,.012,.013,.284,-.366,.122,M_PAPER);
        barBox(m, f, .103,.034,.045,-.266,-.356,.126,M_WOOL);
        barLathe(m, 56, new double[][] {{.055,.249},{.104,.249},{.108,.245}},
            f.mul(Xf.rotX(90)),barMat(M_IRON),true,false);
        // Circular UV fan: no square corners or transparent surface over the surround.
        for (int i = 0; i < 56; i++) {
            double a = i * Math.PI / 28, b = (i+1)*Math.PI/28;
            art.tri(f.point(0,0,.109),f.point(.244*Math.cos(a),.244*Math.sin(a),.109),
                f.point(.244*Math.cos(b),.244*Math.sin(b),.109),
                new double[] {.125,.125}, new double[] {.125 + .122*Math.cos(a), .125 - .122*Math.sin(a)},
                new double[] {.125 + .122*Math.cos(b), .125 - .122*Math.sin(b)});
        }
        for (double[] d : new double[][] {{.015,.104,6},{-.062,-.023,-9},{.111,-.081,17}}) {
            Xf p = f.mul(Xf.move(d[0],d[1],.109)).mul(Xf.rotY(d[2])).mul(Xf.rotX(80));
            barLathe(m, 8, new double[][] {{0,.001},{.024,.002},{.03,.005},{.065,.005},{.072,.002},{.115,.002}},
                p,barMat(M_STEEL),true,false);
            for (int i : new int[] {0, 90}) barBox(m,p.mul(Xf.rotY(i)),.023,.031,.001,0,.109,0,M_CANISTER);
        }
    }

    private static void cabinet(Mesh m, Mesh art, Xf f) {
        double[] grain = barCell(784, 528, 228, 464);
        for (int hand : new int[] {-1,1}) {
            for (double z : new double[] {.12,.347}) barBox(m,f,.073,.12,.068,1.08*hand,.06,z,M_DARK);
        }
        barBox(m,f,2.24,.681,.314,0,.46,.217,M_BAKELITE);
        barBox(m,f,2.32,.052,.372,0,.824,.233,M_BARK);
        barBox(m,f,2.27,.048,.323,0,.118,.223,M_DARK);
        for (int i = 0; i < 4; i++) {
            double x = (i-1.5)*.546;
            for (int row = 0; row < 3; row++) {
                double y = .260 + row*.208;
                if ((i==0 && row==1) || (i==1 && row==2) || (i==3 && row<2)) {
                    barBox(m,f,.531,.19,.008,x,y,.378,M_BLACK);
                    for (int s : new int[]{-1,1}) barBox(m,f,.017,.024,.021,x+.237*s,y-.055,.382,M_PLANK);
                    continue;
                }
                Xf drawer = f.mul(Xf.move(x,y,.384)).mul(Xf.rotZ((i==1 && row==1) ? 2.8 : 0));
                art.box(.531,.19,.02,drawer,grain,grain);
                for (int s : new int[] {-1,1}) stud(m,drawer,.063*s,0,.01,.014,M_BRASS);
                if (i!=2 || row!=1) barBox(m,drawer,.14,.012,.017,0,0,.021,M_BRASS);
            }
        }
        // Evacuation map, souvenirs, a candle and the message left for the next arrival.
        Xf cork = f.mul(Xf.move(.022,1.795,.01)).mul(Xf.rotZ(-.9));
        barBox(m,cork,1.995,1.11,.032,0,0,.006,M_BAKELITE);
        barBox(m,cork,1.938,1.055,.018,0,0,.023,M_BARK);
        barSheet(art,cork,1.386,.924,-.195,0,.034,1.4,barCell(0,512,768,512));
        for (int s : new int[] {-1,1}) {
            for (int j : new int[] {-1,1}) stud(m,cork,-.195+.657*s,.410*j,.034,.01,M_CANISTER);
        }
        for (int i = 0; i < 3; i++) {
            double x = .721 + .018*i, y = .32 - .309*i;
            Xf pic = cork.mul(Xf.move(x,y,.034)).mul(Xf.rotZ(i == 1 ? 6 : -5));
            barSheet(m,pic,.32,.249,0,0,0,0,barMat(M_PAPER));
            if (i == 1) barSheet(m,pic,.314,.244,0,0,.002,0,barPic(P_NEWS));
            else barSheet(m,pic,.296,.206,0,.006,.002,0,barPic(i == 0 ? P_NOTE : P_MAP));
            stud(m,pic,0,.108,.002,.009,M_CANISTER);
        }
        double[][] route = {{-.654,-.17,.039},{-.279,-.11,.039},{.163,.28,.039}};
        for (int i = 0; i < 3; i++) {
            double[] p = route[i];
            stud(m,cork,p[0],p[1],.034,.009,M_JRED);
            if (i > 0) barLimb(m,cork,route[i-1],p,.0025,.0025,barMat(M_WRED));
        }
        Xf top = f.mul(Xf.move(0,.851,0));
        // One empty tin on its side. A disconnected tongue of metal is still
        // curled off the rim. The other cans only left rust marks.
        Xf tin = top.mul(Xf.move(-.877,.042,.298)).mul(Xf.rotY(-37)).mul(Xf.rotZ(-90));
        barLathe(m,14,new double[][]{{0,.042},{.116,.042}},tin,barPic(P_CAN_CORN),false,true,true);
        barLathe(m,14,new double[][]{{.116,.042},{.119,.038},{.011,.038}},tin,barMat(M_RUST),true,false);
        barBox(m,tin.mul(Xf.move(-.041,.118,0)).mul(Xf.rotZ(35)),.005,.044,.024,0,.022,0,M_STEEL);
        for (int i=0;i<5;i++) BarBack.ring(m,top.mul(Xf.move(-.905+.124*i,0,.123+.023*(i%2))),i+2);
        barFlat(m,top,.26,.159,-.405,.001,.278,11,barPic(P_SHEET));
        barFlat(m,top,.358,.25,.13,.001,.246,-6,barPic(P_NEWS));
        barFlat(m,top,.19,.141,.201,.002,.264,13,barPic(P_NOTE));
        barStub(m,top.mul(Xf.move(.438,0,.195)));
        BarBack.chips(m,top.mul(Xf.move(.799,0,.235)),.399,.181,M_GREEN_E,7);
        BarBack.empty(m,top.mul(Xf.move(.996,0,.191)),M_GREEN_E,38,true);
        barFlat(m,f,.287,.175,-.728,.007,.562,-26,barPic(P_NEWS));
    }

    private static void grille(Mesh m, Xf f) {
        barBox(m,f,.748,.36,.027,0,0,.004,M_IRON);
        for (int i = 0; i < 8; ++i) {
            barBox(m, f.mul(Xf.move(0,.14-i*.04,.036)).mul(Xf.rotX(-36)), .68,.013,.05,0,0,0,M_METAL);
        }
        for (int i : new int[] {-1,1}) {
            barBox(m,f,.036,.36,.055,.359*i,0,.029,M_STEEL);
            for (int j : new int[] {-1,1}) stud(m,f,.359*i,.149*j,.056,.006,M_COAL);
        }
    }

    private static void utility(Mesh m, Xf f) {
        barBox(m,f,.358,.514,.074,0,1.57,.038,M_IRON);
        barBox(m,f,.340,.492,.023,-.007,1.57,.084,M_OLIVE);
        barBox(m,f,.124,.065,.01,-.031,1.68,.099,M_TIN);
        barBox(m,f,.084,.013,.008,-.031,1.68,.106,M_IRON);
        barBox(m,f,.027,.087,.015,.118,1.58,.103,M_IRON);
        for (double x : new double[] {-.087, .016, .09}) {
            barLimb(m,f,new double[] {x,1.81,.043}, new double[] {x,2.996,.043},.014,.014,barMat(M_METAL));
            for (double y : new double[] {1.86, 2.45, 2.92}) barBox(m,f,.041,.023,.067,x,y,.034,M_IRON);
        }
        grille(m,f.mul(Xf.move(-.075,2.854,.063)));
    }

    // A work coat kept by the draughty door. Cross sections with small,
    // irregular pleats getting wider below the shoulders.
    private static void jacket(Mesh m, Xf at, int cloth) {
        double[][] rows = {{0,.049,.043},{-.092,.205,.083},{-.24,.184,.078},
            {-.44,.165,.082},{-.60,.177,.09},{-.778,.196,.091}};
        for (int i = 0; i < 32; ++i) {
            double a = i*Math.PI/16, b = (i+1)*Math.PI/16;
            for (int j = 0; j < rows.length - 1; ++j) {
                double[][] p = new double[4][];
                for (int k = 0; k < 4; ++k) {
                    int r = j + (k == 1 || k == 2 ? 1 : 0);
                    double t = k < 2 ? a : b;
                    double[] row = rows[r];
                    double fold = Math.sin(9*t + r*.32)*r*.019 + Math.cos(5*t)*.042;
                    p[k] = at.point(row[1]*Math.cos(t)*(1+fold),row[0]+fold*.093,row[2]*Math.sin(t)*(1+fold));
                }
                m.quad(p[0],p[3],p[2],p[1],barMat(j == 4 ? M_WOOL : cloth));
            }
        }
        // Open lower hem, buttoned collar, two sleeves, pockets and cuffs.
        barLathe(m,12,new double[][] {{-.09,.06},{-.036,.078},{.009,.055},{.009,.044},{-.08,.037}},
            at,barMat(M_GLOVE),false,false);
        barBox(m,at,.019,.664,.016,0,-.415,.083,M_GLOVE);
        for (int i = 0; i < 5; i++) stud(m,at,0,-.18-i*.118,.091,.005,M_BRASS);
        for (int s : new int[] {-1,1}) {
            double x = s*.244;
            double[] a = {s*.155,-.079,0}, b = {x,-.393,.014}, c = {x*.92,-.664,.086};
            barLimb(m,at,a,b,.065,.069,barMat(cloth));
            barLimb(m,at,b,c,.07,.051,barMat(cloth));
            barLimb(m,at,c,new double[] {x*.919,-.705,.089},.053,.05,barMat(M_GLOVE));
            Xf pocket = at.mul(Xf.move(s*.089,-.48,.074)).mul(Xf.rotY(s*17)).mul(Xf.rotZ(s*8));
            barBox(m,pocket,.10,.118,.016,0,0,0,cloth);
            barBox(m,pocket,.111,.027,.017,0,.053,.006,M_GLOVE);
            stud(m,pocket,0,.052,.015,.006,M_BRASS);
        }
    }

    private static void coats(Mesh m, Mesh art, Xf f) {
        double[] grain = barCell(802, 535, 216, 464);
        for (int hand : new int[] {-1,1}) {
            for (double z : new double[] {.107,.372}) barBox(m,f,.058,.406,.051,.985*hand,.208,z,M_DARK);
            barBox(m,f,.089,.092,.35,.985*hand,.335,.248,M_BAKELITE);
        }
        barBox(m,f,2.035,.056,.055,0,.183,.107,M_BARK);
        for (int i = 0; i < 3; i++) {
            double z = .14 + i*.116;
            art.box(2.217,.049,.112,f.mul(Xf.move(0,.433,z)),grain,grain);
            for (int s : new int[] {-1,1}) barBox(m,f,.01,.004,.01,s*.986,.459,z,M_IRON);
        }
        barBox(m,f,2.178,.32,.052,0,.758,.082,M_BARK);
        barBox(m,f,2.24,.185,.054,0,1.936,.028,M_BAKELITE);
        barBox(m,f,2.312,.044,.251,0,2.077,.129,M_BARK);
        for (int i = 0; i < 7; i++) {
            double x = (i-3)*.338;
            barLimb(m,f,new double[] {x,1.91,.042},new double[] {x,1.91,.128},.014,.011,barMat(M_BRASS));
            barLimb(m,f,new double[] {x,1.91,.128},new double[] {x,1.977,.153},.011,.016,barMat(M_BRASS));
            stud(m,f,x,1.91,.055,.022,M_METAL);
        }
        jacket(m,f.mul(Xf.move(-.676,1.969,.142)).mul(Xf.rotZ(-11)),M_JACKET);
        // Frayed, stripy scarf hanging in two unequal lengths from one peg.
        for (int arm = 0; arm < 2; ++arm) {
            Xf peg = f.mul(Xf.move(1.014,1.968,.17)).mul(Xf.rotZ(arm*10-6));
            barBox(m,peg,.094,.788-.21*arm,.021,0,-.372+.105*arm,.034*arm,M_LEATHER);
            for (int row = 0; row < 3; ++row) {
                barBox(m,peg,.095,.023,.024,0,-.717+row*.046+.21*arm,.034*arm,M_CREAM);
            }
            for (int j = 0; j < 8; ++j) {
                barBox(m,peg,.004,.042+j%3*.011,.007,j*.012-.042,-.78+.21*arm,.034*arm,M_BARK);
            }
        }
        // The mate to the boot and the second coat are gone.
        {
            Xf boot = f.mul(Xf.move(-.531, .007, .218)).mul(Xf.rotY(37));
            barBox(m,boot,.114,.032,.257,0,.018,.041,M_COAL);
            barLathe(m,12,new double[][] {{.03,.068},{.1,.063},{.17,.071},{.23,.079},{.23,.065},{.092,.056}},
                boot,barMat(M_BAKELITE),false,false);
            barLathe(m,12,new double[][] {{.026,.061},{.076,.054},{.092,.033}},
                boot.mul(Xf.move(0,0,.072)).mul(Xf.scale(1,1,1.61)),barMat(M_BAKELITE),true,false);
            for (int k=0;k<4;k++) barBox(m,boot,.084,.007,.009,0,.112+k*.02,.062,M_GLOVE);
        }
        // The little case was turned out, one clasp still hanging. An old
        // boarding stub and the outline of its lining are all that's left.
        Xf bag = f.mul(Xf.move(.516,.459,.261)).mul(Xf.rotY(-4));
        barBox(m,bag,.563,.014,.283,0,.009,0,M_BARK);
        barBox(m,bag,.535,.007,.255,0,.019,0,M_LEATHER);
        barFlat(m,bag,.153,.078,-.127,.024,.024,-16,barPic(P_PLATE));
        Xf lid = bag.mul(Xf.move(0,.114,-.143)).mul(Xf.rotX(-6));
        barBox(m,lid,.56,.272,.016,0,.136,0,M_BARK);
        barBox(m,lid,.531,.247,.008,0,.136,.011,M_LEATHER);
        barBox(m,lid,.506,.028,.009,0,.104,.019,M_DARK);
        for (int s : new int[] {-1,1}) {
            barBox(m,bag,.563,.11,.015,0,.064,s*.138,M_BARK);
            barBox(m,bag,.017,.11,.268,.271*s,.064,0,M_BARK);
            barBox(m,bag,.032,.11,.016,s*.175,.064,.142,M_DARK);
            barBox(m,lid,.024,.261,.017,s*.175,.138,.016,M_DARK);
            barBox(m,bag,.016,.022,.029,s*.079,.074,.158,M_METAL);
        }
        barBox(m,bag.mul(Xf.rotZ(-17)),.039,.042,.011,-.187,.019,.158,M_BRASS);
        barBox(m,bag,.17,.023,.018,0,.074,.171,M_BAKELITE);
        barFlat(m,f,.201,.145,-.097,.46,.256,-22,barPic(P_SHEET));
        barFlat(m,f,.139,.105,-.14,.462,.197,9,barPic(P_NEWS));
        barFlat(m,f,.188,.113,.726,.007,.577,32,barPic(P_NOTE));
        // Fine snow through the door has caught on the outer end of the bench.
        Random dust = new Random(2178);
        for (int i=0;i<34;i++) {
            double x = -1.053 + .696 * Math.pow(dust.nextDouble(),2), z = .114 + .262*dust.nextDouble();
            double w = .005 + .032*dust.nextDouble();
            Xf flake = f.mul(Xf.move(x,.459+dust.nextDouble()*.002,z)).mul(Xf.rotY(i*57));
            barBox(m,flake,w,.0018,w*.571,0,.001,0,i%5==1?M_ICE:M_STEEL);
        }
    }

    private static void radiator(Mesh m, Xf f) {
        for (int i = 0; i < 19; i++) {
            double x = (i-9)*.082;
            Xf fin = f.mul(Xf.move(x,.079,.119)).mul(Xf.scale(.45,1,1));
            barLathe(m, 10, new double[][] {{0,.051},{.03,.078},{.539,.078},{.603,.087},{.633,.067},{.648,.035}},
                fin,barMat(i%5 == 0 ? M_WOOL : M_METAL),true,true);
        }
        for (double y : new double[] {.158,.637}) {
            barLimb(m,f,new double[] {-.922,y,.119},new double[] {.899,y,.119},.036,.036,barMat(M_IRON));
        }
        for (int hand : new int[] {-1,1}) {
            barLimb(m,f,new double[] {.888*hand,.007,.119},new double[] {.888*hand,.69,.119},.024,.024,barMat(M_RUST));
            for (double y : new double[] {.052,.562,.637}) {
                barLathe(m,8,new double[][] {{y,.039},{y+.042,.039}},f.mul(Xf.move(.888*hand,0,.119)),barMat(M_IRON),true,true);
            }
            barBox(m,f,.088,.104,.12,hand*.645,.059,.12,M_IRON);
        }
        barLathe(m,12,new double[][] {{.695,.071},{.722,.071}},f.mul(Xf.move(.888,0,.119)),barMat(M_LEATHER),true,true);
    }

    private static void notices(Mesh m, Mesh art, Xf side) {
        Xf gig = side.mul(Xf.move(-.129,1.836,.009)).mul(Xf.rotZ(-4.3));
        barSheet(m,gig,.46,.392,0,0,0,0,barMat(M_TOWEL));
        barSheet(art,gig,.429,.362,0,0,.002,0,barCell(1056,832,224,192));
        for (int i : new int[] {-1,1}) {
            barBox(m,gig.mul(Xf.move(i*.207,.17,.005)).mul(Xf.rotZ(i*-37)),
                .081,.021,.001,0,0,0,M_CARDBOARD);
        }
        Xf lost = side.mul(Xf.move(2.093,1.722,.013)).mul(Xf.rotZ(3));
        barSheet(art,lost,.414,.518,0,0,0,0,barCell(1024,512,256,320));
        stud(m,lost,0,.251,0,.007,M_CANISTER);
        // Two tabs already taken, the remaining ones curling off the wall.
        for (int i=0;i<9;i++) {
            double x = (i-4)*.046;
            Xf tab = lost.mul(Xf.move(x,-.258,0)).mul(Xf.rotX(-3-(i*7)%12));
            if (i == 3 || i == 7) {
                barSheet(m,tab,.043,.019,0,-.009,0,i,barMat(M_CREAM));
            } else {
                barSheet(art,tab,.043,.179,0,-.0895,0,0,barCell(1024,832,32,144));
            }
        }
        Xf clipping = side.mul(Xf.move(2.503,1.626,.009)).mul(Xf.rotZ(-11));
        barSheet(m,clipping,.246,.185,0,0,0,0,barPic(P_NEWS));
        stud(m,clipping,0,.073,0,.006,M_BRASS);
    }

    private static void phone(Mesh m, Mesh art, Xf f) {
        barBox(m,f,.626,1.067,.056,0,1.565,.041,M_BAKELITE);
        barBox(m,f,.544,.813,.086,0,1.531,.086,M_IRON);
        barBox(m,f,.508,.58,.023,0,1.642,.139,M_STEEL);
        barBox(m,f,.508,.174,.017,0,1.232,.139,M_JACKET);
        barBox(m,f,.58,.042,.25,0,1.096,.126,M_BARK);
        barBox(m,f,.16,.054,.03,.095,1.235,.159,M_IRON);
        barBox(m,f,.117,.028,.02,.095,1.235,.178,M_BLACK);
        barBox(m,f,.096,.035,.01,0,1.858,.156,M_COAL);
        barSheet(art,f,.201,.154,0,2.013,.071,0,barCell(1792,0,256,200));
        barSheet(art,f,.117,.139,.176,1.796,.152,0,barCell(1792,207,256,305));
        barBox(m,f,.178,.227,.03,.051,1.566,.169,M_IRON);
        for (int i=0;i<12;i++) {
            double x = i%3*.051, y = 1.638-(i/3)*.049;
            barBox(m,f,.036,.034,.021,x,y,.195,M_TIN);
            barSheet(art,f,.036,.034,x,y,.206,0,barCell(768+i*64,448,64,64));
        }
        barSheet(art,f,.197,.049,.043,1.396,.152,-3,barCell(1536,448,256,64));
        // Cast handset on the left fork and an armoured cord dropping free.
        barBox(m,f,.131,.025,.065,-.145,1.755,.18,M_IRON);
        barLimb(m,f,new double[] {-.145,1.479,.225},new double[] {-.145,1.81,.225},.029,.028,barMat(M_COAL));
        for (double y : new double[] {1.458,1.812}) {
            barLathe(m,14,new double[][] {{0,.055},{.02,.054},{.059,.039},{.082,.031}},
                f.mul(Xf.move(-.145,y,.17)).mul(Xf.rotX(90)),barMat(M_COAL),true,true);
        }
        double[][] cord = {{-.145,1.437,.202},{-.176,1.305,.199},{-.245,1.254,.202},{-.322,1.182,.194},
            {-.344,.96,.172},{-.386,.894,.164},{-.425,.901,.129},{-.457,.956,.127},{-.453,1.157,.143},
            {-.395,1.306,.16},{-.249,1.415,.137}};
        for (int i=1;i<cord.length;i++) barLimb(m,f,cord[i-1],cord[i],.006,.006,barMat(M_IRON));
        barLimb(m,f,new double[] {0,2.091,.033},new double[] {0,3.184,.033},.012,.012,barMat(M_IRON));
        barBox(m,f,.185,.033,.125,.11,1.135,.121,M_CARDBOARD);
        barFlat(m,f,.183,.123,.11,1.152,.121,0,barPic(P_NEWS));
        Xf message = f.mul(Xf.move(-.54,1.73,.005)).mul(Xf.rotZ(7));
        barSheet(art,message,.253,.164,0,0,0,0,barCell(1280,832,300,192));
        stud(m,message,.025,.064,0,.008,M_JRED);
    }
}
