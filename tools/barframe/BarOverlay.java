import java.awt.AlphaComposite;
import java.awt.Color;
import java.awt.Graphics2D;
import java.awt.image.BufferedImage;
import java.awt.image.DataBufferInt;
import java.io.File;
import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.IntBuffer;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.HashMap;
import java.util.Map;
import java.util.Objects;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import javax.imageio.ImageIO;

import org.json.JSONObject;
import org.lwjgl.BufferUtils;
import static org.lwjgl.glfw.GLFW.*;
import static org.lwjgl.opengl.GL33.*;
import se.krka.kahlua.j2se.J2SEPlatform;
import se.krka.kahlua.j2se.MathLib;
import se.krka.kahlua.luaj.compiler.LuaCompiler;
import se.krka.kahlua.stdlib.BaseLib;
import se.krka.kahlua.stdlib.CoroutineLib;
import se.krka.kahlua.stdlib.StringLib;
import se.krka.kahlua.stdlib.TableLib;
import se.krka.kahlua.vm.JavaFunction;
import se.krka.kahlua.vm.KahluaTable;
import se.krka.kahlua.vm.KahluaThread;
import se.krka.kahlua.vm.KahluaUtil;
import se.krka.kahlua.vm.LuaCallFrame;

/**
 * Standalone room, author 13 Dec. Run the mod's actual stories and layout kit.
 * The bridge supplies just the game's window, keyboard, translations and BMFont
 * glyphs. No save files, no DEV, no game UI classes, no alternate script.
 */
final class BarOverlay implements AutoCloseable {
    private static final String THEME = "lua/client/Knox/KnoxTheme.lua";
    private static final String STORIES = "lua/client/Knox/KnoxBarStories.lua";
    private static final String TEXT = "lua/shared/Translate/RU/IG_UI.json";
    private final Path media;
    private final KahluaThread lua;
    private final KahluaTable env, scene, ui, script;
    private final Map<String, Font> fonts = new HashMap<>();
    private final Object[] look = new Object[7];
    private boolean flip, dirty = true;
    private Object version;
    private int width, height, left, top, right, bottom;
    private BufferedImage canvas;
    private Graphics2D g;
    private IntBuffer pixels;
    private int program, vertexArray, texture;

    static long revision(File mod) {
        File media = new File(mod,"42/media");
        return new File(media,THEME).lastModified() + new File(media,STORIES).lastModified()
            + new File(media,TEXT).lastModified();
    }

    BarOverlay(File mod, long window, int w, int h) throws Exception {
        media = mod.toPath().resolve("42/media");
        J2SEPlatform platform = new J2SEPlatform();
        // J2SEPlatform.newEnvironment looks in the current folder for stdlib.
        // Keep the walker's and the CLI's working directory intact instead.
        env = platform.newTable();
        env.rawset("_G",env);
        MathLib.register(platform,env);
        BaseLib.register(env);
        StringLib.register(platform,env);
        CoroutineLib.register(platform,env);
        TableLib.register(platform,env);
        lua = new KahluaThread(platform,env);
        lua.debugOwnerThread = Thread.currentThread();
        KahluaUtil.setWorkerThread(env,lua);
        Path game = Path.of(J2SEPlatform.class.getProtectionDomain().getCodeSource().getLocation().toURI()).getParent();
        load(game.resolve("stdlib.lua"));
        JSONObject messages = new JSONObject(Files.readString(media.resolve(TEXT)));
        env.rawset("getText",(JavaFunction)(f,n) -> {
            String key = (String)f.get(0);
            return f.push(messages.optString(key,key));
        });
        env.rawset("isKeyDown",(JavaFunction)(f,n) ->
            f.push(window != 0 && glfwGetKey(window,integer(f,0)) == GLFW_PRESS));
        KahluaTable keys = platform.newTable();
        keys.rawset("KEY_E",(double)GLFW_KEY_E);
        keys.rawset("KEY_UP",(double)GLFW_KEY_UP);
        keys.rawset("KEY_DOWN",(double)GLFW_KEY_DOWN);
        keys.rawset("KEY_RETURN",(double)GLFW_KEY_ENTER);
        for (int i=1; i<=3; i++) keys.rawset("KEY_"+i,(double)(GLFW_KEY_0+i));
        env.rawset("Keyboard",keys);
        env.rawset("knoxFontHeight",(JavaFunction)(f,n) -> f.push((double)font(f).lineHeight));
        env.rawset("knoxTextWidth",(JavaFunction)(f,n) -> f.push((double)font(f).width((String)f.get(2))));
        env.rawset("knoxTextInk",(JavaFunction)(f,n) -> f.push(font(f).ink((String)f.get(2))));
        env.rawset("knoxDrawText",(JavaFunction)(f,n) -> {
            Font face = font(f);
            int x = integer(f,3), y = integer(f,4);
            Color color = color(f,5,8);
            String text = (String)f.get(2);
            g.setComposite(AlphaComposite.SrcOver.derive(color.getAlpha()/255f));
            for (int i=0; i<text.length(); i++) {
                Glyph glyph = face.glyphs.get(text.charAt(i));
                if (glyph == null) continue;
                if (glyph.w > 0) {
                    int px = x+glyph.dx, py = y+glyph.dy;
                    g.drawImage(glyph.tint(color),px,py,null);
                    include(px,py,glyph.w,glyph.h);
                }
                x += glyph.advance;
            }
            g.setComposite(AlphaComposite.SrcOver);
            return 0;
        });
        run("""
            local function none() end
            local function yes() return true end
            local function zero() return 0 end
            Events = {OnGameStart={Add=none}, OnPreUIDraw={Add=none}}
            getFileReader, getFileWriter, getTextOrNull = none, none, none
            knoxFontReady, knoxFontCovers = yes, yes
            viewer = {clock=0, heroAt={{shownAt=0},{shownAt=0},{shownAt=0}}}
            panel = {javaObject={getAbsoluteX=zero, getAbsoluteY=zero, getXScroll=zero, getYScroll=zero}}
            local core = {getScreenWidth=function() return panel.width end, getScreenHeight=function() return panel.height end}
            function resizeViewer()
                getCore = function() return core end
                KnoxTheme.refresh()
                getCore = nil
            end
            ""","standalone window");
        scene = (KahluaTable)env.rawget("viewer");
        if ("low".equals(System.getProperty("bar.wick"))) scene.rawset("wickLow",true);
        ui = (KahluaTable)env.rawget("panel");
        scene.rawset("flipGarland",(JavaFunction)(f,n) -> { flip=!flip; return 0; });
        ui.rawset("drawRect",(JavaFunction)(f,n) -> rect(f,false));
        ui.rawset("drawRectBorder",(JavaFunction)(f,n) -> rect(f,true));
        load(media.resolve("lua/shared/Knox/KnoxStorage.lua"));
        load(media.resolve(THEME));
        ((KahluaTable)env.rawget("KnoxTheme")).rawset("active",true);
        resize(w,h);
        load(media.resolve(STORIES));
        script = (KahluaTable)env.rawget("KnoxBarStories");
        call(script.rawget("enter"),scene);
        look[0] = scene;
    }

    private void run(String code,String name) throws Exception {
        call(LuaCompiler.loadstring(code,name,env));
    }

    private void load(Path path) throws Exception {
        run(Files.readString(path),path.getFileName().toString());
    }

    private void call(Object fn,Object... args) {
        Object[] r = lua.pcall(fn,args);
        if (r.length == 0 || !Boolean.TRUE.equals(r[0]))
            throw new IllegalStateException("Lua: " + java.util.Arrays.toString(r));
    }

    boolean walkEnabled() {
        return Boolean.TRUE.equals(script.rawget("walkEnabled"));
    }

    boolean open() {
        return Boolean.TRUE.equals(((KahluaTable)scene.rawget("story")).rawget("open"));
    }

    void dismiss() {
        call(script.rawget("close"),scene);
    }

    boolean wickLow() {
        return Boolean.TRUE.equals(scene.rawget("wickLow"));
    }

    void start(String id,double time) {
        scene.rawset("clock",time);
        call(script.rawget("start"),scene,id.matches("[0-9]+") ? Double.valueOf(id) : id);
    }

    boolean update(float[] view,int offset,double time) {
        scene.rawset("clock",time);
        for (int i=0;i<6;i++) look[i+1]=(double)view[i+offset];
        call(script.rawget("update"),look);
        boolean result = flip;
        flip = false;
        return result;
    }

    private void resize(int w,int h) {
        if (width==w && height==h) return;
        width=w;
        height=h;
        ui.rawset("width",(double)w);
        ui.rawset("height",(double)h);
        call(env.rawget("resizeViewer"));
        canvas=null;
        dirty=true;
    }

    private static int integer(LuaCallFrame f,int i) {
        return (int)Math.round((Double)f.get(i));
    }

    private static float channel(LuaCallFrame f,int i) {
        return Math.max(0,Math.min(1,((Double)f.get(i)).floatValue()));
    }

    private static Color color(LuaCallFrame f,int i,int alpha) {
        return new Color(channel(f,i),channel(f,i+1),channel(f,i+2),channel(f,alpha));
    }

    private int rect(LuaCallFrame f,boolean border) {
        int x=integer(f,1),y=integer(f,2),w=integer(f,3),h=integer(f,4);
        if (w<=0 || h<=0) return 0;
        include(x,y,w,h);
        g.setColor(color(f,6,5));
        if (border) g.drawRect(x,y,w-1,h-1);
        else g.fillRect(x,y,w,h);
        return 0;
    }

    private void include(int x,int y,int w,int h) {
        left=Math.max(0,Math.min(left,x));
        top=Math.max(0,Math.min(top,y));
        right=Math.min(width,Math.max(right,x+w));
        bottom=Math.min(height,Math.max(bottom,y+h));
    }

    private Font font(LuaCallFrame f) {
        String key = f.get(0)+"_"+integer(f,1);
        return fonts.computeIfAbsent(key,k -> {
            try { return new Font(media.resolve("fonts/knox"),k); }
            catch(IOException e) { throw new UncheckedIOException(e); }
        });
    }

    // The full-size canvas keeps the very same pixel coordinates as the Lua
    // element. Only send the occupied rectangle to GL, once per revision.
    private void paint() {
        if (canvas==null) canvas=new BufferedImage(width,height,BufferedImage.TYPE_INT_ARGB_PRE);
        g=canvas.createGraphics();
        try {
            g.setComposite(AlphaComposite.Clear);
            if (right>left && bottom>top) g.fillRect(left,top,right-left,bottom-top);
            g.setComposite(AlphaComposite.SrcOver);
            left=width; top=height; right=bottom=0;
            call(script.rawget("draw"),scene,ui);
        } finally {
            g.dispose();
            g=null;
        }
        int w=right-left,h=bottom-top;
        if (w<=0 || h<=0) return;
        if (pixels==null || pixels.capacity()<w*h) pixels=BufferUtils.createIntBuffer(w*h);
        int[] data=((DataBufferInt)canvas.getRaster().getDataBuffer()).getData();
        pixels.clear();
        for (int j=bottom-1;j>=top;j--) pixels.put(data,j*width+left,w);
        pixels.flip();
        if (program==0) init();
        glBindTexture(GL_TEXTURE_2D,texture);
        glTexImage2D(GL_TEXTURE_2D,0,GL_RGBA8,w,h,0,GL_BGRA,GL_UNSIGNED_INT_8_8_8_8_REV,pixels);
    }

    void draw(int w,int h) {
        resize(w,h);
        Object key=((KahluaTable)scene.rawget("story")).rawget("version");
        glActiveTexture(GL_TEXTURE0);
        if (dirty || key==null || !Objects.equals(key,version)) {
            paint();
            dirty=false;
            version=key;
        }
        if (right<=left || bottom<=top) return;
        glViewport(left,h-bottom,right-left,bottom-top);
        glDisable(GL_DEPTH_TEST);
        glEnable(GL_BLEND);
        glBlendFunc(GL_ONE,GL_ONE_MINUS_SRC_ALPHA);
        glUseProgram(program);
        glBindVertexArray(vertexArray);
        glBindTexture(GL_TEXTURE_2D,texture);
        glDrawArrays(GL_TRIANGLES,0,3);
        glBindTexture(GL_TEXTURE_2D,0);
        glUseProgram(0);
        glBindVertexArray(0);
        glDisable(GL_BLEND);
        glViewport(0,0,w,h);
    }

    private void shader(int type,String source) {
        int s=glCreateShader(type);
        try {
            glShaderSource(s,source);
            glCompileShader(s);
            if (glGetShaderi(s,GL_COMPILE_STATUS)==0) throw new IllegalStateException(glGetShaderInfoLog(s));
            glAttachShader(program,s);
        } finally {
            glDeleteShader(s);
        }
    }

    private void init() {
        program=glCreateProgram();
        shader(GL_VERTEX_SHADER,"""
            #version 330 core
            out vec2 uv;
            void main() {
                uv=vec2((gl_VertexID << 1) & 2, gl_VertexID & 2);
                gl_Position=vec4(uv*2.0-1.0,0,1);
            }
            """);
        shader(GL_FRAGMENT_SHADER,"""
            #version 330 core
            in vec2 uv;
            uniform sampler2D layer;
            out vec4 color;
            void main() { color=texture(layer,uv); }
            """);
        glLinkProgram(program);
        if (glGetProgrami(program,GL_LINK_STATUS)==0) throw new IllegalStateException(glGetProgramInfoLog(program));
        vertexArray=glGenVertexArrays();
        texture=glGenTextures();
        glBindTexture(GL_TEXTURE_2D,texture);
        glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MIN_FILTER,GL_NEAREST);
        glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MAG_FILTER,GL_NEAREST);
    }

    @Override public void close() {
        if(texture!=0) glDeleteTextures(texture);
        if(program!=0) glDeleteProgram(program);
        if(vertexArray!=0) glDeleteVertexArrays(vertexArray);
    }

    // Same atlas metrics as AngelCodeFont and the ink bounds in KnoxFonts.
    private static final class Font {
        private static final Pattern FIELD=Pattern.compile("=(-?\\d+)");
        final Map<Character,Glyph> glyphs=new HashMap<>();
        int lineHeight;

        Font(Path root,String key) throws IOException {
            BufferedImage page=ImageIO.read(root.resolve(key+"_0.png").toFile());
            for(String line:Files.readAllLines(root.resolve(key+".fnt"))) if (line.startsWith("char ")) {
                Matcher fields=FIELD.matcher(line);
                int[] d=new int[8];
                for(int i=0;i<d.length;i++) {
                    if (!fields.find()) throw new IOException("BMFont: "+line);
                    d[i]=Integer.parseInt(fields.group(1));
                }
                glyphs.put((char)d[0],new Glyph(page,d));
                lineHeight=Math.max(lineHeight,d[4]+d[6]);
            }
        }

        int width(String text) {
            int pen=0;
            for(int i=0;i<text.length();i++) {
                Glyph d=glyphs.get(text.charAt(i));
                if (d!=null) pen+=i==text.length()-1?d.w:d.advance;
            }
            return pen;
        }

        String ink(String text) {
            int l=Integer.MAX_VALUE,t=l,r=Integer.MIN_VALUE,b=r,pen=0;
            for(int i=0;i<text.length();i++) {
                Glyph d=glyphs.get(text.charAt(i));
                if (d==null) continue;
                if (d.r>=0) {
                    l=Math.min(l,pen+d.dx+d.l);
                    t=Math.min(t,d.dy+d.t);
                    r=Math.max(r,pen+d.dx+d.r);
                    b=Math.max(b,d.dy+d.b);
                }
                pen+=d.advance;
            }
            return r<l?"":l+","+t+","+r+","+b;
        }
    }

    private static final class Glyph {
        final int w,h,dx,dy,advance;
        final int[] mask;
        int l=Integer.MAX_VALUE,t=l,r=-1,b=-1;
        final Map<Integer,BufferedImage> tinted=new HashMap<>();

        Glyph(BufferedImage page,int[] d) {
            w=d[3]; h=d[4]; dx=d[5]; dy=d[6]; advance=d[7];
            mask=new int[w*h];
            for (int j=0;j<h;j++) for(int i=0;i<w;i++) {
                int a=page.getRGB(d[1]+i,d[2]+j)>>>24;
                mask[j*w+i]=a<<24;
                if(a<96) continue;
                l=Math.min(l,i); t=Math.min(t,j); r=Math.max(r,i+1); b=Math.max(b,j+1);
            }
        }

        BufferedImage tint(Color color) {
            return tinted.computeIfAbsent(color.getRGB()&0xffffff, rgb->{
                BufferedImage img=new BufferedImage(w,h,BufferedImage.TYPE_INT_ARGB);
                int[] out=((DataBufferInt)img.getRaster().getDataBuffer()).getData();
                for (int i=0;i<mask.length;i++) out[i]=mask[i]|rgb;
                return img;
            });
        }
    }
}
