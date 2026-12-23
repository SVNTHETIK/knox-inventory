package knox.java;

import static java.lang.Math.*;
import static knox.java.BarShelter.*;
import static knox.java.KnoxBarFrame.CAPSULE;
import static knox.java.KnoxBarFrame.CAPSULES;
import static knox.java.KnoxBarFrame.HEROES;
import static knox.java.KnoxBarFrame.U;

/**
 * 16 Dec 2026. Reuse the game's animated shadow capsules and the positions
 * of backpacks actually taken off. No copies of the scenery or per-frame
 * distance transforms. Snow sees solid volumes; large windblown props go
 * around the whole silhouette, including a hand above a chair.
 */
final class WinterSeats {
    static final int BAG = 4;
    private static final float SLOP = .018f * U;
    private final float[] pose = new float[HEROES * CAPSULES * CAPSULE];
    private final int[] counts = new int[HEROES];
    private final float[] bags = new float[HEROES * BAG];
    private final float[] cx = new float[2 * HEROES], cz = new float[2 * HEROES], cr = new float[2 * HEROES];
    private final char[] columns = new char[S]; // 240 x 240 < 65536
    final long[] solid = new long[S];
    private int used, circles;

    private boolean changed(float[] bodies, int[] count, float[] items) {
        for (int h = 0; h < HEROES; h++) {
            if (count[h] != counts[h]) return true;
            int first = h * CAPSULES * CAPSULE;
            for (int j = first, end = first + count[h] * CAPSULE; j < end; j++) {
                if (abs(bodies[j] - pose[j]) > SLOP) return true;
            }
        }
        return !java.util.Arrays.equals(items, bags);
    }

    void update(float[] bodies, int[] count, float[] items) {
        if (!changed(bodies, count, items)) return;
        for (int j = 0; j < used; j++) solid[columns[j]] = 0L;
        used = circles = 0;
        System.arraycopy(bodies, 0, pose, 0, pose.length);
        System.arraycopy(count, 0, counts, 0, counts.length);
        System.arraycopy(items, 0, bags, 0, bags.length);
        for (int h = 0; h < HEROES; h++) {
            int b = h * BAG;
            if (bags[b+3] > 0) {
                float x = bags[b]/U, y = bags[b+1]/U, z = bags[b+2]/U;
                block(x, y+.14f, z, .24f);
                block(x, y+.34f, z, .22f);
                guard(x, z, .36f);
            }
            if (counts[h] == 0) continue;
            float x0 = 8, x1 = -8, z0 = 8, z1 = -8;
            int j = h * CAPSULES * CAPSULE;
            for (int i = 0; i < counts[h]; i++, j += CAPSULE) {
                float r = pose[j+6]/U;
                float ax = pose[j]/U, ay = pose[j+1]/U, az = pose[j+2]/U;
                float bx = pose[j+3]/U, by = pose[j+4]/U, bz = pose[j+5]/U;
                if (!(r > 0 && r < 1 && abs(ax)<7 && abs(bx)<7 && abs(az)<9 && abs(bz)<9
                        && abs(ay)<4 && abs(by)<4)) continue;
                x0 = min(x0, min(ax,bx)-r); x1 = max(x1, max(ax,bx)+r);
                z0 = min(z0, min(az,bz)-r); z1 = max(z1, max(az,bz)+r);
                float dx = bx-ax, dy = by-ay, dz = bz-az;
                int steps = 1 + (int)(sqrt(dx*dx+dy*dy+dz*dz)*12.5);
                for (int k = 0; k <= steps; k++) {
                    float t = (float)k / steps;
                    block(ax+t*dx, ay+t*dy, az+t*dz, r+.074f);
                }
            }
            if (x1 > x0) {
                float x = (x1-x0)*.5f, z = (z1-z0)*.5f;
                guard(x0+x, z0+z, (float)sqrt(x*x+z*z)+.115f);
            }
        }
    }

    private void guard(float x, float z, float r) {
        cx[circles] = x;
        cz[circles] = z;
        cr[circles++] = r;
    }

    private void block(float x, float y, float z, float r) {
        int a = cell(x-r,z-r), b = cell(x+r,z+r);
        int right = b%W - a%W;
        for (int row = a; row <= b; row += W) {
            float dz = midZ(row)-z, section = r*r-dz*dz;
            for (int k = row; k <= row+right; k++) {
                float dx = midX(k)-x, sq = section-dx*dx;
                if (sq < 0) continue;
                float half = (float)sqrt(sq);
                int low = max(0,(int)((y-half)*20)), high = min(63,(int)((y+half)*20));
                if (low > high) continue;
                if (solid[k] == 0) columns[used++] = (char)k;
                solid[k] |= (-1L << low) & (-1L >>> (63-high));
            }
        }
    }

    float clearance(float x, float z, float room) {
        for (int i = 0; i < circles && room > 0; i++) {
            float dx=x-cx[i], dz=z-cz[i], d=dx*dx+dz*dz, test=cr[i]+room;
            if (d < test*test) room = max(0, (float)sqrt(d)-cr[i]);
        }
        return room;
    }
}
