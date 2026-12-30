package knox.java;

import fmod.javafmod;
import java.io.File;
import java.util.HashMap;
import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.ZomboidFileSystem;
import zombie.core.Core;

/** Audio from the settings mockup, kept off the world and menu ambience buses (2026-12-08). */
public final class KnoxSettingsAudio {
    private static final String DIR = "media/sound/knox_settings/";
    private static final String[] LOOP_FILES = {"rummage.ogg", "music.ogg"};
    private static final long[] channels = new long[LOOP_FILES.length];
    private static final HashMap<String, Long> sounds = new HashMap<>();
    private static final float MASTER = 0.35f;

    // Author's audit, 2026-12-30. These handles belong to the previous
    // mixer too. Calling Stop or Release on them after a reload is unsafe.
    static void forgetMixer() {
        java.util.Arrays.fill(channels, 0L);
        sounds.clear();
    }

    @LuaMethod(name = "knoxSettingsSample", global = true)
    public static void sample(String take, double volume) {
        float gain = gain(volume, Core.getInstance().getOptionSoundVolume());
        if (take != null && gain > 0) start(take, gain, false);
    }

    @LuaMethod(name = "knoxSettingsLoop", global = true)
    public static void loop(int slot, double volume, boolean muffled) {
        if (slot < 0 || slot >= channels.length) return;
        Core core = Core.getInstance();
        float gain = gain(volume, slot == 0 ? core.getOptionSoundVolume() : core.getOptionMusicVolume());
        long channel = channels[slot];
        if (gain <= 0) {
            KnoxCamp.stop(channel);
            channels[slot] = 0L;
            return;
        }
        try {
            if (!KnoxCamp.alive(channel)) {
                channels[slot] = 0L;
                channel = start(LOOP_FILES[slot], gain, true);
                if (channel == 0L) return;
                channels[slot] = channel;
            }
            javafmod.FMOD_Channel_SetVolume(channel, gain);
            if (slot == 1) KnoxCamp.muffle(channel, muffled ? 0.18f : 1f);
            javafmod.FMOD_Channel_SetPaused(channel, false);
        } catch (RuntimeException e) {
            KnoxCamp.stop(channel);
            channels[slot] = 0L;
        }
    }

    private static long start(String file, float gain, boolean loop) {
        Long sound = sounds.get(file);
        if (sound == null) {
            if (file.contains("/") || file.contains("\\") || !file.endsWith(".ogg")) return 0L;
            String path = ZomboidFileSystem.instance.getAbsolutePath(DIR + file);
            if (path == null) {
                // DEV: files added while the game is open are missing from its startup index.
                String knownSound = ZomboidFileSystem.instance.getAbsolutePath("media/sound/knox_radio_static.wav");
                if (knownSound == null) return 0L;
                File local = new File(new File(knownSound).getParentFile(), "knox_settings/" + file);
                if (!local.isFile()) return 0L;
                path = local.getAbsolutePath();
            }
            sound = javafmod.FMOD_System_CreateSound(path, 8L | (loop ? 2L : 0L));
            if (sound == 0L) return 0L;
            sounds.put(file, sound);
        }
        long channel = javafmod.FMOD_System_PlaySound(sound, true);
        if (channel == 0L) return 0L;
        javafmod.FMOD_Channel_SetVolume(channel, gain);
        if (!loop) javafmod.FMOD_Channel_SetPaused(channel, false);
        return channel;
    }

    private static float gain(double volume, int gameVolume) {
        return MASTER * (float) Math.max(0, Math.min(4, volume)) * Math.max(0, Math.min(10, gameVolume)) / 10f;
    }
}
