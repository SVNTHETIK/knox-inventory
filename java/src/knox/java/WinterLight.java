package knox.java;

import zombie.core.skinnedmodel.advancedanimation.AnimatedModel;
import zombie.core.skinnedmodel.shader.Shader;
import zombie.core.textures.ColorInfo;
import zombie.iso.IsoGridSquare;

/**
 * 16 Dec 2026, author. The character shader has five lights. Sample the
 * diffuse sky, the moving sun/moon, oil, the individual live bulbs as one
 * directional lobe, and the smoker's ember. Keep the hero's seat exposure,
 * original fade/hover and the game's own clothing, alpha and skin shader.
 * Copy a complete sky at once, never ask the main thread to wait for GL.
 */
final class WinterLight {
    private static final float UNIT = KnoxBarFrame.U;
    private final float[] at = new float[25 * 4], power = new float[25 * 3];
    private final float[] axis = new float[3], sky = new float[3], beam = new float[3];
    private final IsoGridSquare.ResultLight[] lights = new IsoGridSquare.ResultLight[5];
    private final ColorInfo colour = new ColorInfo();
    private final float[] ambient = new float[3], direct = new float[3];
    private final float[] oil = new float[6], bulbs = new float[6];
    private int count;
    private boolean ready;
    private float darkness, bounceGain;

    WinterLight() {
        for (int i = 0; i < lights.length; i++) lights[i] = new IsoGridSquare.ResultLight();
    }

    synchronized void publish(boolean cycle, BarDay d, float[] locations, float[] colours, int live) {
        ready = cycle;
        if (!cycle) return;
        count = live;
        darkness = Math.max(0f, 1f-d.day*5f);
        // Average the actual filament output, including fades and the selected dye.
        bounceGain = live>1 ? 1f/(live-1) : 0f;
        System.arraycopy(locations, 0, at, 0, 4 * live);
        System.arraycopy(colours, 0, power, 0, 3 * live);
        System.arraycopy(d.axis, 0, axis, 0, 3);
        System.arraycopy(d.sky, 0, sky, 0, 3);
        System.arraycopy(d.beam, 0, beam, 0, 3);
    }

    // Same distances in metres and two lobes as cycle/lightV.glsl. A very
    // small amount of the bounced light reaches the underside of a sleeve.
    private void sample(float x, float y, float z, float fill, float exposure) {
        x /= UNIT;
        y /= UNIT;
        z /= UNIT;
        java.util.Arrays.fill(bulbs, 0f);
        java.util.Arrays.fill(oil, 0f);
        for (int i = 0; i < count; i++) {
            int p = i * 4, c = i * 3;
            float dx = at[p] - x, dy = at[p+1] - y, dz = at[p+2] - z;
            float r = at[p+3], d = dx*dx + dy*dy + dz*dz;
            if (r <= 0 || d >= r*r) continue;
            float a = 1f - d/(r*r);
            float w = a*a * (i == 0 ? 1f/(.083f+d) : .46f/(.208f+d) + 1.15f/(2.21f+d));
            if (i != 0) {
                boolean solid = GarlandPalette.colour != null;
                float t = Math.max(0f, Math.min(1f, solid ? (d-.22f)/7.78f : (d-1.2f)/13.8f));
                w *= 1f + (solid ? -.5f : .27f)*t*t*(3f-2f*t);
            }
            float[] light = i == 0 ? oil : bulbs;
            float weight = w * (power[c] + power[c+1] + power[c+2]) / (float) Math.sqrt(.001f+d);
            light[0] += dx * weight;
            light[1] += dy * weight;
            light[2] += dz * weight;
            for (int j = 0; j < 3; j++) light[j+3] += power[c+j] * w;
        }
        for (int j = 0; j < 3; j++) {
            float bounce = bulbs[j+3] * .13f + oil[j+3] * .09f;
            float returnLight = bounceGain * Math.max(0f, Math.min(1f,(z+5.4f)/3.8f));
            float channel = 0f;
            for (int i=1;i<count;i++) channel += power[i*3+j];
            bounce += returnLight * channel * (j==0?.30f:j==1?.276f:.246f);
            ambient[j] = fill * (.115f + 1.24f * sky[j]) + bounce;
            direct[j] = exposure * sky[j] * .54f;
        }
    }

    private static void set(IsoGridSquare.ResultLight l, float x, float y, float z,
                            float r, float g, float b, float fx, float fz) {
        float inv = 100f / (float) Math.sqrt(.0000001f + x*x + y*y + z*z);
        l.x = Math.round((z*fx - x*fz) * inv);
        l.y = Math.round((x*fx + z*fz) * inv);
        l.z = Math.round(y * inv);
        l.r = r;
        l.g = g;
        l.b = b;
        l.radius = r + g + b > .0001f ? 100000 : 0;
    }

    // The game's 0.45 multiplier is undone as in KnoxMenu.knoxMenuLight.
    synchronized boolean actor(AnimatedModel model, float x, float y, float z, float fx, float fz,
                               float fill, float exposure, float tint, float ember) {
        if (!ready || model == null) return false;
        if (exposure < 0f) {
            // 21 Dec, author. Snow returns the blue sky into the shadowed side of passers-by.
            float snow = darkness * (.74f + .26f*Math.min(1f,Math.max(0f,(-z/UNIT-8f)*.2f)));
            for (int j = 0; j < 3; j++)
                ambient[j] = .014f + sky[j]*(.63f+.42f*snow) + snow*(j==0?.042f:j==1?.072f:.13f);
            for (IsoGridSquare.ResultLight l : lights) l.radius = 0;
            set(lights[0], axis[0], axis[1], axis[2], beam[0]*.37f, beam[1]*.37f, beam[2]*.37f, fx, fz);
        } else {
            sample(x, y, z, fill, exposure);
            // The door guard stands directly under the last cluster of bulbs.
            // One sample lights the complete outfit, including the bag. Reduce
            // that lobe and its own diffuse return, preserving the sky and sun.
            if (Math.abs(x / UNIT - 2.7f) < .35f && Math.abs(z / UNIT + 6.95f) < .35f) {
                for (int j = 0; j < 3; j++) {
                    float blocked = bulbs[j+3] * .57f;
                    ambient[j] -= blocked * .13f;
                    bulbs[j+3] -= blocked;
                }
            }
            ember *= darkness;
            set(lights[0], -.155f, .384f, -.91f, direct[0], direct[1], direct[2], fx, fz);
            set(lights[1], 0, -.35f, .94f, ember, ember*.48f, ember*.19f, 0, 1);
            set(lights[2], bulbs[0], bulbs[1], bulbs[2], bulbs[3], bulbs[4], bulbs[5], fx, fz);
            set(lights[3], oil[0], oil[1], oil[2], oil[3], oil[4], oil[5], fx, fz);
            float sun = exposure * exposure * .46f;
            set(lights[4], axis[0], axis[1], axis[2], beam[0]*sun, beam[1]*sun, beam[2]*sun, fx, fz);
        }
        colour.set(ambient[0]/.45f, ambient[1]/.45f, ambient[2]/.45f, 1f);
        model.setAmbient(colour, false, false);
        model.setTint(tint, tint, tint);
        model.setLights(lights, .5f, .5f, .5f);
        return true;
    }

    synchronized boolean prop(Shader shader, float x, float y, float z, float scale) {
        if (!ready) return false;
        sample(x, y + .14f, z, .093f, .57f);
        shader.setTint(scale, scale, scale);
        shader.setAmbient(ambient[0], ambient[1], ambient[2]);
        KnoxMenu.directional(shader, 0, -.155f, .384f, -.91f, direct[0], direct[1], direct[2]);
        KnoxMenu.directional(shader, 1, axis[0], axis[1], axis[2], beam[0]*.15f, beam[1]*.15f, beam[2]*.15f);
        float len = (float) Math.sqrt(bulbs[0]*bulbs[0] + bulbs[1]*bulbs[1] + bulbs[2]*bulbs[2]);
        if (len < 1.e-5f) KnoxMenu.directional(shader, 2, 0, 1, 0, 0, 0, 0);
        else KnoxMenu.directional(shader, 2, bulbs[0]/len, bulbs[1]/len, bulbs[2]/len, bulbs[3], bulbs[4], bulbs[5]);
        KnoxMenu.directional(shader, 3, at[0]-x/UNIT, at[1]-y/UNIT, at[2]-z/UNIT, oil[3], oil[4], oil[5]);
        return true;
    }
}
