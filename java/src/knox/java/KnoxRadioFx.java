package knox.java;

import java.util.Random;
import java.util.function.LongPredicate;

import fmod.javafmodJNI;

/**
 * The radio by the fire as a radio (the author, 2026-10-15: the channel's
 * low-pass alone was "not a radio"; hiss, interference, a bit of room asked
 * for). The menu's own music, while it plays "from the radio", goes through
 * FMOD's multiband EQ (on a channel group of its own - below): a small
 * speaker's band, highs and lows cut, a nasal bump in the middle.
 * And the air: the signal swells and sinks a little all the time, and now and
 * then sinks away for a moment into the air's noise (media/sound/knox_radio/
 * air.wav, made by Knox), which goes through the same speaker. The steady hiss
 * under it all is KnoxRadioStatic (Lua).
 *
 * The game's FMOD bridge creates an effect by its type number, and those
 * numbers moved between FMOD versions: the EQ is told apart by what parameters
 * it has, not trusted by number.
 *
 * The EQ alone is the sound the author knows and chose. A breakup, a box's echo
 * and a reverb were here from the start, and their checks never passed (FMOD
 * clips a value out of range and says nothing). Found and turned on 2026-11-04,
 * they made the fire and the bar sound alike and bad: gone again (the author,
 * 2026-11-05, "it was better before"). Their values: git, 8d8d7bd.
 */
public class KnoxRadioFx {

    // FMOD 2.03's numbers (looked at first; the rest are searched)
    static final int GUESS_EQ = 32;
    // FMOD_DSP_MULTIBAND_EQ_FILTER_TYPE
    static final int F_OFF = 0, F_LOWPASS_24 = 2, F_HIGHPASS_24 = 5, F_PEAKING = 9;

    static boolean tried;
    static long eq;
    static long attachedTo;
    static boolean on;

    static final Random rnd = new Random();
    static final double p1 = rnd.nextDouble() * 6.28, p2 = rnd.nextDouble() * 6.28, p3 = rnd.nextDouble() * 6.28;
    static long dropAt, dropLen, nextDrop;
    // the winter bar's radio is smashed (KnoxBarSound, 2026-10-31): it cuts out for a moment or longer
    static boolean broken;
    // The loading screen: its frames come far apart, and the bar's cuts, knocks and moving EQ, made
    // for a menu's frames, jump from one to the next - the music crackled (the author, 2026-11-05).
    // They rest while a game loads; the bar's own sound in the menu is as it was.
    static boolean loading;

    static void forgetMixer() {
        eq = group = attachedTo = noiseCh = dropAt = 0L;
        groupFx = tried = tunedBroken = false;
        KnoxBarRadio.forgetMixer();
    }

    static boolean attach(long group, long eq) {
        if (group == 0L || eq == 0L) return false;
        KnoxSoundSystem active = KnoxSoundSystem.active;
        return (active == null ? javafmodJNI.FMOD_ChannelGroup_AddDSP(group, 0, eq)
                               : active.attach(group, eq)) == 0;
    }

    static int f(long d, int i, float v) {
        if (KnoxSoundSystem.active != null) return KnoxSoundSystem.active.number(d, i, v);
        return javafmodJNI.FMOD_DSP_SetParameterFloat(d, i, v);
    }

    static int n(long d, int i, int v) {
        if (KnoxSoundSystem.active != null) return KnoxSoundSystem.active.integer(d, i, v);
        return javafmodJNI.FMOD_DSP_SetParameterInt(d, i, v);
    }

    // how each one takes its values (FMOD_OK is 0)
    static boolean isEq(long d) {
        return n(d, 0, 0) == 0 && n(d, 4, 0) == 0 && n(d, 8, 0) == 0 && n(d, 12, 0) == 0 && n(d, 16, 0) == 0
            && f(d, 1, 1000f) == 0 && f(d, 19, 0f) == 0;
    }

    static long create(int type) {
        try {
            if (KnoxSoundSystem.unavailable) return 0L;
            if (KnoxSoundSystem.active != null) return KnoxSoundSystem.active.create(type);
            return javafmodJNI.FMOD_System_CreateDSPByType(type);
        } catch (Throwable t) {
            return 0L;
        }
    }

    static void release(long d) {
        try {
            if (d == 0L) return;
            if (KnoxSoundSystem.active != null) KnoxSoundSystem.active.release(d);
            else javafmodJNI.FMOD_DSP_Release(d);
        } catch (Throwable t) {
            // gone
        }
    }

    /** The effect that takes values as `is` says: the guess first, then every type there is. */
    static long find(int guess, LongPredicate is) {
        long d = create(guess);
        if (d != 0L) {
            if (is.test(d)) return d;
            release(d);
        }
        // The Viewpoint bridge uses FMOD 2.03. Do not probe arbitrary effects.
        if (KnoxSoundSystem.active != null || KnoxSoundSystem.unavailable) return 0L;
        for (int t = 1; t <= 40; t++) {
            if (t == guess) continue;
            d = create(t);
            if (d == 0L) continue;
            boolean ok = false;
            try {
                ok = is.test(d);
            } catch (Throwable e) {
                ok = false;
            }
            if (ok) return d;
            release(d);
        }
        return 0L;
    }

    static void make() {
        if (tried) return;
        KnoxSoundSystem.ensure();
        tried = true;
        try {
            eq = find(GUESS_EQ, KnoxRadioFx::isEq);
            campTone();
            tunedBroken = false;
            System.out.println("[Knox] radio sound: eq " + (eq != 0L));
        } catch (Throwable t) {
            System.out.println("[Knox] radio sound: no effects (" + t + ")");
            eq = 0L;
        }
    }

    /** The speaker's band as the fire has it, and its nasal middle. (A car's radio too.) */
    static void campTone() {
        if (eq == 0L) return;
        n(eq, 0, F_HIGHPASS_24); f(eq, 1, 320f); f(eq, 2, 0.707f);
        n(eq, 4, F_LOWPASS_24); f(eq, 5, 3300f); f(eq, 6, 0.707f);
        n(eq, 8, F_PEAKING); f(eq, 9, 1500f); f(eq, 10, 1.1f); f(eq, 11, 6f);
        n(eq, 12, F_PEAKING); f(eq, 13, 600f); f(eq, 14, 1.0f); f(eq, 15, -3f);
        n(eq, 16, F_OFF);
    }

    // Which radio the EQ is tuned for: the fire's or the bar's (KnoxBarRadio; the author,
    // 2026-11-01: each its own sound). Tab goes between them with the music playing.
    static boolean tunedBroken;

    static void tune(long ch) {
        if (tunedBroken == broken) return;
        tunedBroken = broken;
        if (broken) {
            KnoxBarRadio.tone(eq);
            KnoxBarRadio.begin(System.currentTimeMillis());
        } else {
            campTone();
            KnoxBarRadio.hush();
            KnoxBarRadio.pitch(ch, 1f);
        }
    }

    /** Are the effects there (else Knox falls back to the channel's low-pass)? */
    static boolean ready() {
        make();
        return eq != 0L;
    }

    // The music and the air play in one channel group of their own, the effects
    // on the group: both come out of the same small speaker. (At first the
    // effects sat on the music's channel and the interference was played beside
    // it - "digital noise over the music, not from the radio": the author,
    // 2026-10-16.)
    static long group, noiseCh;
    static boolean groupFx;
    static final String AIR = "media/sound/knox_radio/air.wav";
    // the air: a breath of it always, and in a dropout the music sinks into it
    static final float AIR_BASE = 0.05f, AIR_DROP = 0.75f, MUSIC_DROP = 0.88f, AIR_BROKEN = 2.6f;

    static boolean makeGroup() {
        if (group != 0L) return groupFx;
        try {
            group = fmod.javafmod.FMOD_System_CreateChannelGroup("KnoxRadio");
            if (group == 0L) return false;
            groupFx = attach(group, eq);
        } catch (Throwable t) {
            groupFx = false;
        }
        return groupFx;
    }

    static void toGroup(long ch, long g) {
        try {
            if (ch != 0L && g != 0L) fmod.javafmod.FMOD_Channel_SetChannelGroup(ch, g);
        } catch (Throwable t) {
            // left where it is
        }
    }

    /** The air's loop, into the radio's group, silent until set. */
    static void startAir() {
        if (KnoxCamp.alive(noiseCh)) return;
        try {
            long sound = fmod.fmod.FMODManager.instance.loadSound(AIR);
            if (sound == 0L) return;
            long ch = fmod.javafmod.FMOD_System_PlaySound(sound, true);
            if (ch == 0L) return;
            fmod.javafmod.FMOD_Channel_SetMode(ch, 8L);
            fmod.javafmod.FMOD_Channel_SetMode(ch, 2L);
            fmod.javafmod.FMOD_Channel_SetVolume(ch, 0f);
            toGroup(ch, group);
            fmod.javafmod.FMOD_Channel_SetPaused(ch, false);
            noiseCh = ch;
        } catch (Throwable t) {
            noiseCh = 0L;
        }
    }

    static void airVolume(float v) {
        try {
            if (noiseCh != 0L) fmod.javafmod.FMOD_Channel_SetVolume(noiseCh, v);
        } catch (Throwable t) {
            // gone
        }
    }

    /** The radio's sound on the channel or off it. */
    static void set(long ch, boolean want) {
        on = want;
        if (ch == 0L) return;
        if (want && attachedTo != ch && ready() && makeGroup()) {
            detach();
            toGroup(ch, group);
            attachedTo = ch;
            startAir();
            nextDrop = System.currentTimeMillis() + 8000L + rnd.nextInt(12000);
        } else if (!want) {
            detach();
        }
    }

    /** Off the radio (before the channel stops, or the radio is turned off): the music back to the master group, the air gone. */
    static void detach() {
        long ch = attachedTo;
        attachedTo = 0L;
        dropAt = 0L;
        KnoxBarRadio.hush();
        KnoxBarRadio.pitch(ch, 1f);
        KnoxCamp.stop(noiseCh);
        noiseCh = 0L;
        if (ch == 0L) return;
        try {
            toGroup(ch, fmod.javafmod.FMOD_System_GetMasterChannelGroup());
        } catch (Throwable t) {
            // gone with its channel
        }
    }

    /** The air hushed (the music paused, or fading out at the game's start). */
    static void quiet() {
        airVolume(0f);
        KnoxBarRadio.hush();
    }

    /**
     * The air's part of the music's volume now (1 with the radio off), the air's
     * own volume set with it: the signal swells and sinks a little all the time,
     * and now and then sinks away into the air for a moment.
     */
    static float level(long ch, float volume) {
        if (!on || attachedTo == 0L || attachedTo != ch) return 1f;
        tune(ch);
        long now = System.currentTimeMillis();
        double t = now / 1000.0;
        // (three slow waves: never quite the same twice)
        double sway = 0.5 + 0.5 * Math.sin(t * 0.41 + p1) * Math.sin(t * 0.17 + p2) + 0.15 * Math.sin(t * 1.3 + p3);
        sway = Math.max(0.0, Math.min(1.0, sway));
        float k = (float) (1.0 - 0.14 * sway);
        double dip = 0.0;
        if (dropAt == 0L && now >= nextDrop) {
            dropAt = now;
            dropLen = broken ? 250L + rnd.nextInt(1500) : 900L + rnd.nextInt(1600);
        }
        if (dropAt != 0L) {
            double p = (now - dropAt) / (double) dropLen;
            if (p >= 1.0) {
                dropAt = 0L;
                nextDrop = now + 15000L + rnd.nextInt(30000);
            } else {
                // (in over a third, eased; out slower)
                double q = p < 0.33 ? p / 0.33 : 1.0 - (p - 0.33) / 0.67;
                dip = (1.0 - Math.cos(Math.PI * q)) / 2.0;
            }
        }
        k *= (float) (1.0 - MUSIC_DROP * dip);
        // (the bar's: more air under it all, and its own faults and cuts)
        float base = broken ? AIR_BASE * AIR_BROKEN : AIR_BASE;
        airVolume(volume * (float) (base * (0.6 + 0.8 * sway) + AIR_DROP * dip));
        if (broken && !loading) k *= KnoxBarRadio.tick(ch, now, volume);
        return k;
    }

    // The switch (the author asked for it, 2026-10-16): the snap of the switch
    // itself, dry; then, through the speaker, the station tuned in - the air
    // with a whistle sliding down to it, the music coming up out of it - or,
    // turned off, the speaker's thump with the air dying. (The game's own radio
    // sounds are in-game events, silent in the menu like its footsteps.)
    // (several takes of each, never the same twice running - one each got old
    // fast: the author, 2026-10-16)
    static final String[] SWITCH = takes("switch", 4), TUNE_IN = takes("tune_in", 4), POWER_OFF = takes("power_off", 3);
    // the card's other buttons: the radio's own push buttons (asked for, 2026-10-16).
    // Real ones, the author's picks: a tape deck's key, two of an old device's
    // buttons, an old plastic button (Artlist; the synthesised ones sounded
    // "too modern, not analogue")
    static final String[] BUTTON = {
        "media/sound/knox_radio/press_1.ogg", "media/sound/knox_radio/press_2.ogg",
        "media/sound/knox_radio/press_3.ogg", "media/sound/knox_radio/press_4.ogg"};
    static final float BUTTON_VOL = 0.45f;
    static final int[] lastTake = {-1, -1, -1, -1};

    // (the bar's sounds by the game's sound slider; the fire's as they were - the author, 2026-11-04)
    static float slider() {
        return broken ? KnoxBarSound.sfx() : 1f;
    }

    static void button() {
        KnoxCamp.play(pick(BUTTON, 3), BUTTON_VOL * slider(), 0.95f + rnd.nextFloat() * 0.1f, false);
    }

    static String[] takes(String name, int n) {
        String[] a = new String[n];
        for (int i = 0; i < n; i++) a[i] = "media/sound/knox_radio/" + name + "_" + (i + 1) + ".wav";
        return a;
    }

    static String pick(String[] set, int slot) {
        int i = rnd.nextInt(set.length);
        if (set.length > 1 && i == lastTake[slot]) i = (i + 1 + rnd.nextInt(set.length - 1)) % set.length;
        lastTake[slot] = i;
        return set[i];
    }
    static final float SWITCH_VOL = 0.35f, TAIL_VOL = 0.6f;

    /** A file through the radio's speaker (its group), once. */
    static void throughSpeaker(String file, float volume) {
        throughSpeaker(file, volume, 1f);
    }

    /** The same at a pitch; its channel, 0 for none. */
    static long throughSpeaker(String file, float volume, float pitch) {
        if (!ready() || !makeGroup()) return 0L;
        tune(attachedTo);   // (with no track playing nothing else has: the switch's tail in a car - QA, 2026-11-04)
        try {
            long sound = fmod.fmod.FMODManager.instance.loadSound(file);
            if (sound == 0L) return 0L;
            long ch = fmod.javafmod.FMOD_System_PlaySound(sound, true);
            if (ch == 0L) return 0L;
            fmod.javafmod.FMOD_Channel_SetMode(ch, 8L);
            fmod.javafmod.FMOD_Channel_SetVolume(ch, volume);
            if (pitch != 1f) fmod.javafmod.FMOD_Channel_SetPitch(ch, pitch);
            toGroup(ch, group);
            fmod.javafmod.FMOD_Channel_SetPaused(ch, false);
            return ch;
        } catch (Throwable t) {
            return 0L;   // no sound
        }
    }

    static void switched(boolean nowOn, float musicVolume) {
        KnoxCamp.play(pick(SWITCH, 0), SWITCH_VOL * slider(), 0.97f + rnd.nextFloat() * 0.06f, false);
        float v = Math.max(0.15f, musicVolume) * TAIL_VOL * slider();
        if (nowOn) {
            throughSpeaker(pick(TUNE_IN, 1), v);
            // the music out of the air: a dropout begun at its deepest
            if (attachedTo != 0L) {
                long now = System.currentTimeMillis();
                dropLen = 1600L;
                dropAt = now - (long) (dropLen * 0.33);
            }
        } else {
            throughSpeaker(pick(POWER_OFF, 2), v);
        }
    }
}