import java.awt.image.BufferedImage;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Random;

/**
 * The walk around the winter bar (author, 2026-12-13). Independent of the camp
 * and the approved props. Compile with MenuGen and the other Bar*.java files,
 * then run BarWinter <mod media> <game media>. Metres, as in KnoxBarWalk.
 */
public final class BarWinter extends MenuGen {
    public static void main(String[] args) throws IOException {
        media = Path.of(args[0]);
        xHeader = readTemplates(Path.of(args[1]).resolve("models_X/Static/Clothes/M_NoseStud.x"));
        for (String folder : new String[] {"models_X/knoxmenu", "textures/knoxmenu", "knox"})
            Files.createDirectories(media.resolve(folder));
        street();
        overhead();
        aisle();
        barDrift("bar_drift");
        BarBack.build();
        BarSides.build();
        BarService.build();
        BarBuck.build();
        BarRations.build();
        BarRelics.build();
        barSurfaces();
        barScripts();
    }

    // Snow has gathered at the facade and along the far fence, but not on
    // the walkers' tracks. The floor under their feet is nominally at zero.
    static double snow(double x, double z) {
        double bank = Math.exp(-Math.pow((z + 8.08) / 1.24, 2));
        double ridge = Math.exp(-Math.pow((z + 17.9) / 1.12, 2));
        double drift = 0.19 + 0.06 * Math.sin(x * 1.7 + z) + 0.07 * Math.cos(2.5 * z - x);
        return 0.045 + 0.013 * Math.sin(z * 4.7 - x) + 0.011 * Math.sin(x * 3 + z)
            + bank * (0.12 + drift + 0.10 * Math.cos(3.85 - x)) + ridge * (0.24 + drift * 1.6);
    }

    static void street() throws IOException {
        Mesh m = new Mesh();
        // One shared vertex per grid point. A small pitch by the door, then
        // increasingly broad steps beyond the fence where there is only mist.
        int nx = 88, nz = 48;
        int[][] ground = new int[nx + 1][nz + 1];
        for (int i = 0; i <= nx; i++) {
            double u = (i - 44.0) / 44, x = 2 + u * (9 + u * u * 18);
            for (int j = 0; j <= nz; j++) {
                double v = (double) j / nz, z = -8 - v * (8.5 + 15 * v * v);
                double e = 0.035;
                double[] n = Mesh.normal(new double[] {0, snow(x, z), 0},
                    new double[] {e, snow(x + e, z), 0}, new double[] {0, snow(x, z - e), -e});
                ground[i][j] = m.vert(new double[] {x, snow(x, z), z}, n, (matX(M_SNOW) + 16.) / BA, (matY(M_SNOW) + 16.) / BA);
                if (i * j == 0) continue;
                int a = ground[i - 1][j - 1], b = ground[i][j - 1], c = ground[i][j], d = ground[i - 1][j];
                m.tris.add(new int[] {a, b, d});
                m.tris.add(new int[] {b, c, d});
            }
        }
        barFinish(m, "bar_snowfield");
        m = new Mesh();
        // Under the porch roof. The soffit, jambs and boards have a thickness
        // even at the limit of travel, looking almost straight up or sideways.
        Random r = new Random(1213);
        Xf f = Xf.id();
        for (double[] hole : BAR_BACK_HOLES) {
            double w = hole[2] - hole[0], x = (hole[0] + hole[2]) / 2;
            for (int s : new int[] {-1, 1}) {
                barBox(m, f, .12, hole[3] - hole[1], .23, x + s * (w * .5 + .06), (hole[1] + hole[3]) * .5, -8.116, M_DARK);
            }
            barBox(m, f, w + .24, .12, .23, x, hole[3] + .06, -8.116, M_BARK);
            if (hole[1] > 0) {
                barBox(m, f, w + .24, .095, .32, x, .80, -8.16, M_BARK);
                barBox(m, f, w + .20, .04, .20, x, .86, -8.21, M_SNOW);
            }
        }
        for (int i = 0; i < 10; i++) barBox(m, f, 13, .07, .175, 0, 2.95 - .017 * i, -8.09 - .18 * i, M_BARK);
        barBox(m, f, 13, .17, .15, 0, 2.68, -9.69, M_DARK);
        barBox(m, f, 13, .08, .08, 0, 2.78, -9.87, M_IRON);
        for (double x : new double[] {-5.6, -2.83, .14, 2.94, 5.73}) {
            barBox(m, f, .14, 2.64, .14, x, 1.32, -9.69, M_BARK);
            barBox(m, f, .20, .15, .20, x, 2.55, -9.69, M_PLANK);
            barBox(m, f, .21, .5, .21, x, .25, -9.69, M_IRON);
            for (int s : new int[] {-1, 1})
                barBox(m, Xf.move(x + s * .29, 2.32, -9.69).mul(Xf.rotZ(-s * 45)), .083, .71, .1, 0, 0, 0, M_BARK);
        }
        for (int i = 0; i < 76; i++) {
            double x = r.nextDouble() * 12 - 6, len = .055 + .43 * Math.pow(r.nextDouble(), 4);
            barLathe(m, 5, new double[][] {{-len, .001}, {0, .012 + .06 * len}}, Xf.move(x, 2.74, -9.88), barMat(M_ICE), false, false);
        }
        // A broken handrail buried in the drift and the flaking, red-flagged mailbox.
        for (double x : new double[] {-5.6, -2.83, .14}) {
            barBox(m, f, 2.8, .10, .09, x + 1.4, .94, -9.69, M_PLANK);
            barBox(m, f, 2.8, .062, .12, x + 1.4, 1.02, -9.69, M_SNOW);
            for (int i = 1; i < 13; i++) {
                if (x > 0 && i > 5 && i <= 9) continue;
                barBox(m, f, .052, .9, .06, x + i * .215, .45, -9.69, M_BARK);
            }
        }
        Xf post = Xf.move(5.62, 0, -10.58).mul(Xf.rotY(-23)).mul(Xf.rotZ(-7));
        barBox(m, post, .095, 1.07, .09, 0, .535, 0, M_BARK);
        barBox(m, post, .20, .22, .45, 0, 1.16, 0, M_SHADE);
        barBox(m, post, .22, .07, .46, 0, 1.3, 0, M_SNOW);
        barBox(m, post, .017, .22, .024, -.114, 1.30, -.03, M_JRED);
        barBox(m, post, .02, .07, .105, -.114, 1.405, .01, M_JRED);
        // Keep the entire length of each walker lane clear.
        for (int i = -7; i <= 7; i++) {
            double x = i * 2.56, z = -17.9;
            barBox(m, f, .14, 1.4, .14, x, .7, z, M_BARK);
            barBox(m, f, .16, .07, .16, x, 1.43, z, M_SNOW);
            if (i == 1 || i == -2) continue;
            for (double y : new double[]{.65, 1.12}) {
                barBox(m, f, 2.56, .12, .09, x + 1.28, y, z + .08, M_BARK);
                barBox(m, f, 2.56, .06, .105, x + 1.28, y + .09, z + .08, M_SNOW);
            }
        }
        for (int i = -2; i < 3; i++) {
            double x = 9 * i + 1.65;
            barBox(m, f, .19, 6.35, .19, x, 3.175, -17.22, M_DARK);
            barBox(m, f, 1.8, .14, .12, x, 5.72, -17.18, M_DARK);
            for (double a : new double[]{-.68, .68}) {
                barBox(m, f, .086, .24, .086, x + a, 5.87, -17.18, M_ICE);
                for (int j = 0; j < 12; j++) {
                    double t = j / 12., b = (j + 1) / 12.;
                    barLimb(m, f, f.point(x + a + t * 9, 6 - 3 * t * (1 - t), -17.18),
                        f.point(x + a + b * 9, 6 - 3 * b * (1 - b), -17.18), .016, .016, barMat(M_BLACK));
                }
            }
        }
        // Torn, overlapping skirts rather than identical cones.
        for (int i = 0; i < 54; i++) {
            double x = -24 + i * .94 + r.nextDouble(), z = -19 - r.nextDouble() * 5, h = 3 + r.nextDouble() * 6;
            barBox(m, f, .14, h * .62, .14, x, h * .31, z, M_BARK);
            for (int j = 0; j < 5; j++) {
                double y = h * (.14 + j * .146), w = h * (.21 - .031 * j);
                for (int b = 0; b < 9; b++) {
                    double a = b * Math.PI * 2 / 9 + j * .7, ax = Math.cos(a), az = Math.sin(a);
                    double d = w * (.65 + r.nextDouble() * .52);
                    double[] uv = barMat(r.nextDouble() < .18 ? M_ICE : M_SHADE);
                    m.tri(f.point(x, y + .28 * h, z), f.point(x + d * ax - .46 * w * az, y, z + d * az + .46 * w * ax),
                        f.point(x + d * ax + .46 * w * az, y + .07 * h * r.nextDouble(), z + d * az - .46 * w * ax), uv, uv, uv);
                }
            }
        }
        barFinish(m, "bar_yard");
    }

    // The worn runner by the sink. Dyes vary between rows. A weave, diamonds
    // and a double border survive best near the edges where no one stood.
    static void aisle() throws IOException {
        int w = 1024, h = 256;
        BufferedImage rug = new BufferedImage(w, 2 * h, BufferedImage.TYPE_INT_RGB);
        int[] palette = {0x3c3930, 0x7b3225, 0x374940, 0xb88c57, 0xd8c595, 0x442524};
        for (int j = 0; j < h; j++) for (int i = 0; i < w; i++) {
            double x = i + .8 * Math.sin(j * .17), y = j + 1.4 * Math.cos(i * .05);
            double edge = Math.min(Math.min(x, w - x), Math.min(y, h - y));
            double ax = Math.abs(Math.IEEEremainder(x - 512, 188)), ay = Math.abs(y - 128);
            double d = ax + ay;
            int k = d < 12 ? 4 : d < 23 ? 1 : d < 30 ? 3 : d < 49 ? 2 : d < 54 ? 4 : d < 69 ? 5 : d < 74 ? 3 : 1;
            if (Math.abs(ax - 94) + ay < 15) k = 3;
            if (edge < 39) k = edge < 3 || edge > 36 ? 5 : edge < 6 || edge > 33 ? 3 : edge < 10 || edge > 29 ? 1 : 2;
            if (edge > 10 && edge < 29 && Math.abs(Math.IEEEremainder((ay > 89 ? x : y), 23)) + Math.abs(edge - 19) < 7) k = 4;
            double patina = fbm(x * .016, y * .025, 128, 792, 5);
            double dye = .90 + .17 * (hash(i, j, 114) - .5) + .43 * (patina - .5) + .053 * (j % 2 - i % 2);
            double wear = smooth(.36, .72, patina) * smooth(0, 75, edge) * .74;
            int color = palette[k];
            int rgb = rgba(dye * lerp(color >> 16, 136, wear) / 255, dye * lerp(color >> 8 & 255, 109, wear) / 255,
                dye * lerp(color & 255, 82, wear) / 255, 1);
            rug.setRGB(i, j, rgb);
            rug.setRGB(i, 2 * h - j - 1, rgb);
        }
        save(rug, "textures/knoxmenu/bar_runner.png");
        Mesh cloth = new Mesh();
        Xf at = Xf.move(.61, .005, 1.901).mul(Xf.rotY(-1.6));
        Random r = new Random(2178);
        for (int i = 0; i < 80; i++) {
            double x = (i - 40) * .04;
            double a = crease(x), b = crease(x + .04);
            cloth.quad(at.point(x, a, .4), at.point(x + .04, b, .4), at.point(x + .04, b, -.4), at.point(x, a, -.4),
                new double[] {i / 80., .499, (i + 1) / 80., .001});
        }
        for (int s : new int[]{-1, 1}) for (int i = 0; i < 67; i++) {
            double x = s * 1.598, z = (i - 33) * .0118, end = x + s * (.02 + .047 * r.nextDouble());
            cloth.quad(at.point(x, .006, z), at.point(end, .001, z + .004), at.point(end, .001, z + .012),
                at.point(x, .006, z + .009), new double[] {.5, .47, .503, .476});
        }
        barFinish(cloth, "bar_runner");

        Mesh m = new Mesh();
        // The missing dog's place below the phone. A red lead, a spring clip and the empty bowls.
        Xf tile = Xf.move(5.58, .006, 1.84).mul(Xf.rotY(-12));
        for (int s : new int[] {-1,1}) {
            Xf bowl = tile.mul(Xf.move(s * .024, 0, s * .158));
            barLathe(m, 24, new double[][] {{0,.137},{.014,.14},{.082,.108},{.086,.096},{.025,.078}},
                bowl, barMat(s == 1 ? M_CANISTER : M_STEEL), true, false);
            barLathe(m, 24, new double[][] {{.078,.112},{.088,.105},{.085,.096}}, bowl, barMat(M_CHROME), false, false);
            barLathe(m, 24, new double[][] {{.006,.14},{.014,.141}}, bowl, barMat(M_IRON), false, false);
        }
        double[][] cord = {{-.10,.01,.32},{-.25,.012,.39},{-.42,.01,.33},{-.46,.01,.18},{-.36,.015,.11},{-.24,.014,.27},
            {-.18,.023,.47},{-.35,.012,.63},{-.5,.01,.6},{-.58,.009,.49},{-.65,.01,.44}};
        for (int i = 1; i < cord.length; i++) barLimb(m, tile, cord[i-1], cord[i], .011, .011, barMat(M_LEATHER));
        barLathe(m, 14, new double[][] {{0,.025},{.006,.025},{.006,.019},{0,.019}},
            tile.mul(Xf.move(-.661,.006,.431)), barMat(M_BRASS), false, false);
        barBox(m, tile, .05,.014,.019,-.699,.008,.427,M_STEEL);
        // A dropped purse of loose change, photographs and a few cards below the till.
        Xf coins = Xf.move(3.43,.006,1.71).mul(Xf.rotY(26));
        barBox(m, coins, .177, .022, .108, 0,.011,0,M_BAKELITE);
        barBox(m, coins, .17,.006,.098,0,.025,.014,M_LEATHER);
        for (int i = 0; i < 14; i++) {
            double a = i * 2.4, rad = .14 + .024 * i;
            barLathe(m, 10, new double[][] {{0,.013},{.002,.013}}, coins.mul(Xf.move(rad * Math.cos(a),0, .17 + rad * Math.sin(a))),
                barMat(i % 3 == 0 ? M_COPPER : M_CHROME), true, false);
        }
        barFlat(m, coins, .087,.061,.094,.002,.146,-22,barPic(P_CARD_SEVEN));
        barFlat(m, coins, .094,.064,-.09,.003,.121,34,barPic(P_CARD_BACK));
        barFlat(m, coins, .092,.068,-.15,.004,.094,12,barPic(P_CARD_SEVEN));
        // Left at the foot of the broom: a chipped plate and its loose fragments.
        Xf crock = Xf.move(-4.77,.006,3.8);
        for (int i = 0; i < 18; i++) {
            double u = .08 + .37 * r.nextDouble(), a = r.nextDouble() * 6.28, radius = .008 + r.nextDouble() * .028;
            Xf shard = crock.mul(Xf.move(u * Math.cos(a), 0, -u + .04 * Math.sin(a))).mul(Xf.rotY(53 * i));
            double[] uv = barMat(i % 4 == 0 ? M_SHADE : M_PLATE);
            m.tri(shard.point(-radius,0,-.013), shard.point(-.012,0,radius), shard.point(radius,.008,0), uv,uv,uv);
        }
        barFinish(m, "bar_remnants");
    }

    static double crease(double x) {
        return .005 + .022 * Math.exp(-Math.pow((x + 1.42) / .064, 2)) + .001 * Math.sin(x * 29);
    }

    static void overhead() throws IOException {
        Mesh m = new Mesh();
        Xf f = Xf.id();
        // Galvanised return duct on the high side, crimped collars, grilles and straps.
        Xf duct = Xf.move(4.76, 2.765, -7.98);
        barBox(m, duct, .435, .332, 12.35, 0, 0, 6.175, M_METAL);
        for (int i = 0; i < 10; i++) {
            double z = .35 + i * 1.28;
            barBox(m, duct, .455, .348, .035, 0, 0, z, M_IRON);
            barBox(m, duct, .463, .353, .014, 0, 0, z, M_STEEL);
            if (i % 3 == 0) {
                barBox(m, duct, .385, .032, .56, 0, -.18, z + .37, M_IRON);
                for (int l = 0; l < 11; l++)
                    barBox(m, duct.mul(Xf.move(0, -.201, z + .144 + .045 * l)).mul(Xf.rotX(27)), .338, .009, .036, 0, 0, 0, M_METAL);
            }
        }
        // Old beam straps and rivets. Two runs of pipe under the braces.
        for (double z : new double[] {-6.2, -3.6, -1.0, 1.6}) {
            for (double x : new double[] {-5.6, -4.7, -1.7, 1.75, 4.76, 5.6}) {
                barBox(m, f, .12, .253, .227, x, 3.08, z, M_IRON);
                for (int s : new int[] {-1, 1}) barBox(m, f, .036, .034, .012, x, 3.04, z + .118 * s, M_METAL);
                if (x == 4.76) {
                    for (int s : new int[] {-1, 1}) barBox(m, f, .012, .36, .04, x + .228 * s, 2.78, z, M_IRON);
                    barBox(m, f, .49, .021, .04, x, 2.593, z, M_IRON);
                }
            }
        }
        for (int i = 0; i < 2; i++) {
            Xf pipe = Xf.move(-4.84 + i * .17, 2.85, -8).mul(Xf.rotX(90));
            double a = .038 - .012 * i;
            barLathe(m, 10, new double[][] {{0, a}, {12.4, a}}, pipe, barMat(i == 0 ? M_RUST : M_STEEL), false, false);
            for (double z : new double[] {1.8, 4.4, 7, 9.6}) {
                barLathe(m, 8, new double[][] {{z - .035, a + .012}, {z + .035, a + .012}}, pipe, barMat(M_IRON), true, true);
                barBox(m, pipe, .036, .04, .142, 0, z, -.074, M_IRON);
            }
        }
        for (double[] p : new double[][] {{-1.25, -5}, {1.7, -4.3}, {-1.75, .2}})
            barLathe(m, 12, new double[][] {{3.145, .055}, {3.17, .103}, {3.20, .103}}, Xf.move(p[0], 0, p[1]), barMat(M_IRON), false, true);
        barFinish(m, "bar_rafters");
    }
}
