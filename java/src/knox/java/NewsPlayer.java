package knox.java;

import java.io.*;
import java.util.*;
import java.util.concurrent.*;
import javax.imageio.ImageIO;
import javax.imageio.stream.ImageInputStreamImpl;
import java.awt.image.BufferedImage;
import java.nio.ByteBuffer;
import java.awt.Transparency;
import java.awt.color.ColorSpace;
import java.awt.image.ComponentColorModel;
import java.awt.image.DataBuffer;
import java.awt.image.Raster;
import java.awt.image.DataBufferByte;
import org.lwjgl.opengl.GL11;
import zombie.core.SpriteRenderer;
import zombie.core.textures.Texture;
import zombie.core.textures.TextureDraw;

// Decode ahead independently of the render queue. An upload owns its buffer
// through postRender, even if the player scrolls away or a frame is skipped.
final class NewsPlayer {
    static final int W = 1280, H = 720;
    private static final long PERIOD = 50_000_000L, PAUSE = 300_000_000L;
    private static final int AHEAD = 3;
    private static final Set<String> NAMES = Set.of("holiday","lights","watch","clock","day","storm","snow","plush","antlers");
    private static final Map<String,NewsPlayer> films = new HashMap<>();
    private static final int IDLE_SECONDS = 4;
    private static final long IDLE = TimeUnit.SECONDS.toNanos(IDLE_SECONDS);
    private static final ThreadPoolExecutor workers = new ThreadPoolExecutor(2, 2, IDLE_SECONDS,
            TimeUnit.SECONDS, new LinkedBlockingQueue<>(), r -> {
        Thread thread = new Thread(r, "Knox news");
        thread.setDaemon(true);
        return thread;
    });
    static { workers.allowCoreThreadTimeOut(true); }
    private static boolean watching;
    private static final ArrayBlockingQueue<ByteBuffer> pool = new ArrayBlockingQueue<>(12);
    // The JDK decoder writes RGB scanlines. Giving it BGR forces a new
    // conversion buffer on each of the 720 rows of every frame (30 Dec 2026).
    private static final ThreadLocal<BufferedImage> pictures = ThreadLocal.withInitial(() -> {
        var colour = new ComponentColorModel(ColorSpace.getInstance(ColorSpace.CS_sRGB),
                false, false, Transparency.OPAQUE, DataBuffer.TYPE_BYTE);
        var raster = Raster.createInterleavedRaster(DataBuffer.TYPE_BYTE, W, H, 3, null);
        return new BufferedImage(colour, raster, false, null);
    });
    private record Frame(long number, ByteBuffer bytes) {}
    private final ArrayBlockingQueue<Frame> ready = new ArrayBlockingQueue<>(AHEAD);
    private final File file;
    private long[] offsets;
    private long last, time;
    private volatile long wanted, next;
    private volatile boolean busy, failed;

    NewsPlayer(File file) { this.file = file; }

    static synchronized void show(String name, Texture texture) {
        if (name == null || !NAMES.contains(name) || texture == null || !texture.isReady()
                || texture.getWidth()!=W || texture.getHeight()!=H
                || texture.getXStart()!=0 || texture.getYStart()!=0) return;
        NewsPlayer film = films.computeIfAbsent(name, n ->
                new NewsPlayer(KnoxBarLua.find("media/knox/news/u14_hd_"+n+".bin")));
        if (film.file != null && !film.failed) film.tick(texture);
    }

    // Closing the news stops tick entirely. One delayed check covers all
    // films. Never touch a worker's queue until its volatile busy clears.
    // Uploads still in flight retain their own buffers through postRender.
    private static synchronized void trim() {
        long now = System.nanoTime();
        boolean playing = false;
        for (NewsPlayer film : films.values()) {
            if (film.busy || now - film.last < IDLE) {
                playing = true;
            } else {
                film.ready.clear();
                film.next = film.wanted;
            }
        }
        if (playing) scheduleTrim();
        else {
            watching = false;
            pool.clear();
        }
    }

    private static void scheduleTrim() {
        CompletableFuture.delayedExecutor(IDLE_SECONDS, TimeUnit.SECONDS).execute(NewsPlayer::trim);
    }

    private static synchronized void recycle(ByteBuffer bytes) {
        if (watching) pool.offer(bytes);
    }

    private void tick(Texture texture) {
        if (!watching) {
            watching = true;
            scheduleTrim();
        }
        long now = System.nanoTime();
        if (last == 0 || now-last >= PAUSE) {
            // Reuse other pages immediately on a switch.
            for (NewsPlayer other : films.values()) {
                if (other == this || other.busy || now-other.last < PAUSE) continue;
                Frame old;
                while ((old=other.ready.poll()) != null) pool.offer(old.bytes);
                other.next = other.wanted;
            }
        } else time += now-last;
        last = now;
        wanted = time / PERIOD;
        Frame due = null;
        for (Frame f; (f=ready.peek()) != null && f.number <= wanted; ) {
            if (due != null) pool.offer(due.bytes);
            due = ready.remove();
        }
        if (!busy && next < wanted+AHEAD && ready.remainingCapacity() > 0) {
            busy = true;
            workers.execute(this::fill);
        }
        if (due != null) SpriteRenderer.instance.drawGeneric(new Upload(texture,due.bytes));
    }

    // Let ImageIO seek inside one length-delimited JPEG without copying
    // the whole frame twice. The surrounding fill owns the file.
    private static final class Jpeg extends ImageInputStreamImpl {
        private final RandomAccessFile in;
        private final long offset, size;

        Jpeg(RandomAccessFile in, long offset, long end) throws IOException {
            this.in = in;
            this.offset = offset;
            size = end - offset;
            in.seek(offset);
        }

        @Override public long length() { return size; }
        @Override public void seek(long pos) throws IOException {
            super.seek(pos);
            in.seek(offset + pos);
        }
        @Override public int read() throws IOException {
            checkClosed();
            bitOffset = 0;
            if (streamPos >= size) return -1;
            int b = in.read();
            if (b >= 0) streamPos++;
            return b;
        }
        @Override public int read(byte[] b, int off, int len) throws IOException {
            checkClosed();
            bitOffset = 0;
            Objects.checkFromIndexSize(off, len, b.length);
            if (len == 0) return 0;
            if (streamPos >= size) return -1;
            int n = in.read(b, off, (int) Math.min(len, size - streamPos));
            if (n > 0) streamPos += n;
            return n;
        }
    }

    private void fill() {
        try (RandomAccessFile in = new RandomAccessFile(file,"r")) {
            if (offsets == null) {
                int count = in.readInt();
                if (count < 1 || count > 1200) throw new IOException("frame count");
                offsets = new long[count+1];
                offsets[0] = 4;
                for (int i=0;i<count;i++) {
                    in.seek(offsets[i]);
                    int size = in.readInt();
                    if (size <= 0 || size > 1024*1024) throw new IOException("frame length");
                    offsets[i+1] = offsets[i]+4+size;
                }
                if (offsets[count]!=in.length()) throw new IOException("film length");
            }
            var reader = ImageIO.getImageReadersByFormatName("JPEG").next();
            try {
                BufferedImage image = pictures.get();
                var param = reader.getDefaultReadParam();
                param.setDestination(image);
                byte[] rgb = ((DataBufferByte)image.getRaster().getDataBuffer()).getData();
                for (int i=0; i<AHEAD && ready.remainingCapacity()>0; i++) {
                    long target = wanted;
                    long number = Math.max(next,target);
                    if (number >= target+AHEAD) break;
                    int index = (int)(number % (offsets.length-1));
                    try (var stream = new Jpeg(in, offsets[index]+4, offsets[index+1])) {
                        reader.setInput(stream,true,true);
                        if (reader.getWidth(0)!=W || reader.getHeight(0)!=H) throw new IOException("frame dimensions");
                        reader.read(0,param);
                    }
                    ByteBuffer buffer = pool.poll();
                    if (buffer == null) buffer = ByteBuffer.allocateDirect(W*H*3);
                    buffer.clear().put(rgb).flip();
                    ready.add(new Frame(number,buffer));
                    next = number+1;
                }
            } finally { reader.dispose(); }
        } catch (Exception ex) {
            failed = true;
            System.err.println("Knox news: "+file.getName()+" "+ex);
        } finally { busy = false; }
    }

    private static final class Upload extends TextureDraw.GenericDrawer {
        private final Texture texture;
        private final ByteBuffer bytes;
        Upload(Texture texture, ByteBuffer bytes) { this.texture=texture; this.bytes=bytes; }
        public void render() {
            if (!texture.isReady() || texture.getID() <= 0) return;
            try (var state = KnoxPixels.unpack()) {
                state.bind(texture.getID());
                GL11.glTexParameteri(GL11.GL_TEXTURE_2D,GL11.GL_TEXTURE_MAG_FILTER,GL11.GL_LINEAR);
                GL11.glTexParameteri(GL11.GL_TEXTURE_2D,GL11.GL_TEXTURE_MIN_FILTER,GL11.GL_LINEAR);
                GL11.glTexSubImage2D(GL11.GL_TEXTURE_2D,0,0,0,W,H,GL11.GL_RGB,GL11.GL_UNSIGNED_BYTE,bytes);
            }
        }
        public void postRender() { recycle(bytes); }
    }
}
