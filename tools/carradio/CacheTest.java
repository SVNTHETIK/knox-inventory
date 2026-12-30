package knox.java;

import java.io.File;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Arrays;
import java.util.Base64;
import zombie.ZomboidFileSystem;
import static knox.java.KnoxMusicNet.*;

/** Author, 2026-12-30. Non-playable test bytes in a fresh cache. No FMOD, real music or profile. */
public final class CacheTest {
    static int checks;

    static void checkThat(boolean ok, String what) {
        checks++;
        if (!ok) throw new AssertionError(what);
    }

    public static void main(String[] args) throws Exception {
        Path root = Files.createTempDirectory("knox-music-test-");
        ZomboidFileSystem.instance.setCacheDir(root.toString());
        Path dir = cacheDir().toPath();
        checkThat(dir.getParent().equals(root), "isolated cache");
        byte[] bytes = new byte[CHUNK + 5];
        bytes[0] = 'I'; bytes[1] = 'D'; bytes[2] = '3';
        String a = Base64.getEncoder().encodeToString(Arrays.copyOfRange(bytes, 0, CHUNK));
        String b = Base64.getEncoder().encodeToString(Arrays.copyOfRange(bytes, CHUNK, bytes.length));
        File own = root.resolve("candidate.bin").toFile();
        Files.write(own.toPath(), bytes);
        String h = sha256(own);
        BY_PATH.put(own.getAbsolutePath(), new Hashed(own.length(), own.lastModified(), h));
        BY_HASH.put(h, own);
        OWN.put(h, own);
        checkThat(fileOf(h).equals(own) && a.equals(knoxNetChunk(h, 0)), "known file");
        checkThat(knoxNetChunk(h, Double.NaN) == null && knoxNetChunk(h, 0.1) == null, "chunk boundaries");
        Files.write(own.toPath(), new byte[]{1, 2});
        checkThat(fileOf(h) == null && knoxNetChunk(h, 0) == null, "changed file cannot play under the old hash");
        checkThat(!knoxNetRecvBegin(h, Double.NaN, "mp3") && !knoxNetRecvBegin(h, 5.2, "mp3"), "bad size");
        checkThat(!knoxNetRecvBegin(h, bytes.length, "other") && !knoxNetRecvBegin("x", 5, "ogg"), "bad name");
        checkThat(knoxNetRecvBegin(h, bytes.length, "mp3"), "begin");
        checkThat(!knoxNetRecvBegin(h, bytes.length, "ogg") && !knoxNetRecvBegin(h, 100, "mp3"), "inconsistent metadata");
        Receiving old = RECV.get(h);
        old.close();
        old.state = 2;
        Files.write(old.part.toPath(), bytes);
        knoxNetRecvCancel(h);
        checkThat(knoxNetRecvBegin(h, bytes.length, "mp3"), "begin after cancelling verifier");
        Receiving current = RECV.get(h);
        checkThat(!old.part.equals(current.part), "unique partial");
        check(old);
        checkThat(!old.part.exists() && current.part.exists() && RECV.get(h) == current && fileOf(h) == null,
            "late verifier cannot rename or delete its replacement");
        checkThat(knoxNetRecv(h, 1, b) == 0 && knoxNetRecv(h, 1, b) == 0 && knoxNetRecvNext(h) == 0,
            "out-of-order and duplicate");
        checkThat(knoxNetRecv(h, 0, a) == 2, "whole transfer");
        long end = System.nanoTime() + 10_000_000_000L;
        while (current.state == 2 && System.nanoTime() < end) Thread.sleep(2);
        checkThat(knoxNetRecvState(h) == 3 && knoxNetRecvState(h) == 0, "finished once");
        File keep = cached(h, "mp3");
        checkThat(knoxNetHave(h, bytes.length, "mp3") == 1 && keep.equals(fileOf(h))
                && Arrays.equals(Files.readAllBytes(keep.toPath()), bytes), "verified bytes");
        String bad = "a".repeat(64);
        checkThat(knoxNetRecvBegin(bad, bytes.length, "mp3") && knoxNetRecv(bad, Double.NaN, a) == -1
                && knoxNetRecvState(bad) == -1, "invalid index");
        checkThat(knoxNetRecvBegin(bad, bytes.length, "mp3") && knoxNetRecv(bad, 0, "X".repeat(2*CHUNK)) == -1
                && knoxNetRecvState(bad) == -1, "oversized part");
        Path note = Files.writeString(dir.resolve("untouched.txt"), "not cached media");
        Path part = Files.writeString(dir.resolve("untouched.part"), "receiving");
        Path other = Files.writeString(dir.resolve("untouched.mp3"), "not ours");
        Path stale = Files.writeString(dir.resolve(bad + ".ogg"), "stale");
        prune(keep, bytes.length);
        checkThat(!Files.exists(stale) && keep.isFile() && Files.exists(other) && Files.exists(note) && Files.exists(part),
            "prune only managed files");
        knoxNetForget(h);
        checkThat(!keep.exists() && fileOf(h) == null, "forget");
        Files.delete(note);
        Files.delete(part);
        Files.delete(other);
        Files.delete(own.toPath());
        Files.delete(dir);
        Files.delete(root);
        System.out.println("Music cache: " + checks + " pass, 0 fail");
    }
}
