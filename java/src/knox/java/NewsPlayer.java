package knox.java;

import java.io.*;
import java.util.*;
import java.util.concurrent.*;
import javax.imageio.ImageIO;
import javax.imageio.stream.MemoryCacheImageInputStream;
import java.awt.image.BufferedImage;
import java.nio.ByteBuffer;
import org.lwjgl.opengl.GL11;
import org.lwjgl.opengl.GL12;
import java.awt.image.DataBufferByte;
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
    private static final ExecutorService workers = Executors.newFixedThreadPool(2, r -> {
        Thread thread = new Thread(r, "Knox news");
        thread.setDaemon(true);
        return thread;
    });
    private static final ArrayBlockingQueue<ByteBuffer> pool = new ArrayBlockingQueue<>(12);
    private static final ThreadLocal<BufferedImage> pictures = ThreadLocal.withInitial(
        () -> new BufferedImage(W,H,BufferedImage.TYPE_3BYTE_BGR));
    private record Frame(long number, ByteBuffer bytes) {}
    private final ArrayBlockingQueue<Frame> ready = new ArrayBlockingQueue<>(AHEAD);
    private final File file;
    private long[] offsets;
    private long last, time;
    private volatile long wanted, next;
    private volatile boolean busy, failed;

    NewsPlayer(File file) { this.file = file; }

    static void show(String name, Texture texture) {
        if (name == null || !NAMES.contains(name) || texture == null || !texture.isReady()
                || texture.getWidth()!=W || texture.getHeight()!=H
                || texture.getXStart()!=0 || texture.getYStart()!=0) return;
        NewsPlayer film = films.computeIfAbsent(name, n ->
                new NewsPlayer(KnoxBarLua.find("media/knox/news/u14_hd_"+n+".bin")));
        if (film.file != null && !film.failed) film.tick(texture);
    }

    private void tick(Texture texture) {
        long now = System.nanoTime();
        if (last == 0 || now-last >= PAUSE) {
            // Recover buffers from other pages without keeping an idle timer.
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
                byte[] bgr = ((DataBufferByte)image.getRaster().getDataBuffer()).getData();
                for (int i=0; i<AHEAD && ready.remainingCapacity()>0; i++) {
                    long target = wanted;
                    long number = Math.max(next,target);
                    if (number >= target+AHEAD) break;
                    int index = (int)(number % (offsets.length-1));
                    in.seek(offsets[index]+4);
                    byte[] jpg = new byte[(int)(offsets[index+1]-offsets[index])-4];
                    in.readFully(jpg);
                    try (var stream = new MemoryCacheImageInputStream(new ByteArrayInputStream(jpg))) {
                        reader.setInput(stream,true,true);
                        if (reader.getWidth(0)!=W || reader.getHeight(0)!=H) throw new IOException("frame dimensions");
                        reader.read(0,param);
                    }
                    ByteBuffer buffer = pool.poll();
                    if (buffer == null) buffer = ByteBuffer.allocateDirect(W*H*3);
                    buffer.clear().put(bgr).flip();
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
            int old = GL11.glGetInteger(GL11.GL_TEXTURE_BINDING_2D);
            int row = GL11.glGetInteger(GL11.GL_UNPACK_ROW_LENGTH);
            try {
                GL11.glBindTexture(GL11.GL_TEXTURE_2D,texture.getID());
                GL11.glPixelStorei(GL11.GL_UNPACK_ROW_LENGTH,0);
                GL11.glTexParameteri(GL11.GL_TEXTURE_2D,GL11.GL_TEXTURE_MAG_FILTER,GL11.GL_LINEAR);
                GL11.glTexParameteri(GL11.GL_TEXTURE_2D,GL11.GL_TEXTURE_MIN_FILTER,GL11.GL_LINEAR);
                GL11.glTexSubImage2D(GL11.GL_TEXTURE_2D,0,0,0,W,H,GL12.GL_BGR,GL11.GL_UNSIGNED_BYTE,bytes);
            } finally {
                GL11.glPixelStorei(GL11.GL_UNPACK_ROW_LENGTH,row);
                GL11.glBindTexture(GL11.GL_TEXTURE_2D,old);
            }
        }
        public void postRender() { pool.offer(bytes); }
    }
}
