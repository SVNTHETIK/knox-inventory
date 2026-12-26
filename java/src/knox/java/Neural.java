package knox.java;

import java.util.concurrent.FutureTask;
import java.util.concurrent.ExecutionException;
import java.util.Locale;
import org.joml.Matrix4f;
import org.joml.Vector3f;
import org.lwjgl.opengl.GL;
import static org.lwjgl.glfw.GLFW.*;
import static org.lwjgl.opengl.GL33.*;
import static org.lwjgl.opengl.GL43.glCopyImageSubData;

/**
 * Winter bar, 16 Dec 2026 (author). A scene frame and its generated images are one
 * group. Only the scene frame advances the camera, simulation and GPU histories.
 * The OpenGL interpolator runs independently of the optional NGX bridge.
 */
public final class Neural implements AutoCloseable {
    public static final int NONE=0, MSAA=1, DLAA=2, QUALITY=3, BALANCED=4, PERFORMANCE=5, ULTRA=6;
    private static final String[] LABEL={"выкл.", "MSAA 4×", "DLAA", "DLSS Quality", "DLSS Balanced", "DLSS Performance", "DLSS Ultra Performance"};
    private static final int[] SCALE={100,100,100,67,58,50,33};
    interface Reconstructor extends AutoCloseable {
        int width();
        int height();
        void open(int w,int h,int scale);
        int resolve(Neural n, int source, int z, int motion);
        void close();
    }
    interface Generator extends AutoCloseable {
        void prepare();
        void open(Request request);
        int factor();
        int maximum();
        int generated(int index);
        void generate(Neural n,int scene,int z,int motion,boolean reset);
        void close();
    }
    record Request(int w,int h,int inputW,int inputH,int factor) {}
    final long window;
    boolean waitForOwner;
    private final boolean interactive;
    private boolean allowSR,allowFG,waitingForKit;
    private int savedAA=MSAA;
    private int wanted=MSAA,selected=-1,requested=1,maximum=2;
    private String message="";
    private Reconstructor sr;
    private Generator fg;
    private Request job,loaded;
    private FutureTask<AutoCloseable> pending;
    private boolean loadingSR;
    private boolean ready,dirty=true,lastFocus=true,badSR,badFG;
    private long idleAfter,lastScene,startedAt,framesAt;
    private int presentation,sourceTexture,sourceFbo,callerRead,callerDraw;
    private final int[] split=new int[1];
    int iw,ih,ow,oh;
    float offsetX,offsetY,near,far,fovY,frameMs;
    boolean resetFrame=true,reopen;
    private boolean forget=true,generationCut=true;
    private int sequence,priorLight=-1;
    private float oldTime=-1f,previousLens;
    private final Matrix4f plain=new Matrix4f(),current=new Matrix4f(),inv=new Matrix4f();
    final Matrix4f previous=new Matrix4f(),clipToPrevious=new Matrix4f();
    private final Matrix4f toDevice=new Matrix4f(),work=new Matrix4f();
    private final Vector3f priorEye=new Vector3f(),forward=new Vector3f();
    final float[] transforms=new float[64],camera=new float[12];
    public long sceneFrames,reconstructions,generations,interpolated,resets;
    private String lastLabel;
    private int outputSamples;

    private volatile boolean srError, fgError;
    int errors() { return (srError ? 1 : 0) | (fgError ? 2 : 0); }
    private final boolean inGame;
    private final java.nio.file.Path nativeDir;

    public Neural(long window,boolean interactive) {
        this(window,interactive,false);
    }

    Neural(long window, boolean interactive, boolean inGame) {
        this.window=window;this.interactive=interactive;
        this.inGame=inGame;
        nativeDir=KnoxNGX.directory();
        String gpu=glGetString(GL_RENDERER);
        allowFG=GL.getCapabilities().OpenGL43;
        var caps=GL.getCapabilities();
        boolean supported=allowFG && caps.GL_EXT_memory_object && caps.GL_EXT_memory_object_win32
            && caps.GL_EXT_win32_keyed_mutex && gpu!=null && gpu.toUpperCase(Locale.ROOT).contains("RTX");
        allowSR=supported && KnoxNGX.available(nativeDir);
        waitingForKit=supported && !allowSR;
        wanted=MSAA;
        System.out.printf("[Knox] winter %s, DLSS %s, Knox FG %s%n",gpu,allowSR,allowFG);
    }

    private static int range(int i){return i>=NONE&&i<=ULTRA?i:MSAA;}
    public void invalidate(){forget=true;generationCut=true;}
    public void requestAA(int next){
        message="";
        srError=false;
        savedAA=wanted=range(next);
        if(wanted>=DLAA&&!allowSR){wanted=MSAA;message="DLSS недоступен";}
        dirty=true;
    }
    public void requestFG(int next){
        if(next<1)throw new IllegalArgumentException("Invalid FG factor");
        fgError=false;
        if(next>maximum)next=maximum;
        if(next>1 && !allowFG){message="Frame Gen недоступен";next=1;}
        else if(next>1)message="";
        requested=next;
        generationCut=true;dirty=true;
    }
    public boolean key(int key,int action,int mods) {
        if(action!=GLFW_PRESS)return false;
        int direction=(mods&GLFW_MOD_SHIFT)!=0?-1:1;
        if(key==GLFW_KEY_F8){
            int count=allowSR?7:2;
            requestAA((wanted+direction+count)%count);
            if(!allowSR)message="DLSS недоступен";
        } else if(key==GLFW_KEY_F9){
            message="";
            requestFG(requested>1?1:2);
        } else return false;
        return true;
    }
    public boolean upscalerAvailable(){return allowSR;}
    public boolean generationAvailable(){return allowFG;}
    public int activeAA(){return pending!=null&&msaa()?MSAA:selected;}
    public int requestedAA(){return wanted;}
    public int requestedFactor(){return requested;}
    public int maximumFactor(){return allowFG?maximum:1;}
    public boolean preparing(){return waitForOwner||pending!=null||selected!=wanted;}
    boolean opening(){return pending!=null&&!pending.isDone();}
    boolean canResume(){return pending==null&&!badSR&&!badFG&&(sr!=null||fg!=null);}
    void standby(){
        // 21 Dec, author. Keep the matched pair across Tab. configure() still
        // retires FG first on an owner, size, mode or factor change.
        ready=false;generationCut=true;dirty=true;
        freeScene();
        invalidate();
        lastScene=0;
        presentation=0;
        sceneFrames=reconstructions=generations=interpolated=resets=0;
    }
    public String notice(){return message;}
    public int activeFactor(){return ready&&fg!=null?fg.factor():1;}
    public int inputWidth(){return iw;}
    public int inputHeight(){return ih;}
    public int availableImages(){return presentation+1;}
    public int samples(){return outputSamples;}
    boolean msaa(){return selected==MSAA||pending!=null&&selected>=DLAA;}
    private int blur=2,iris=2;
    private boolean walkOptics;
    public int blur(){return blur;}
    public int iris(){return iris;}
    public void optics(int motion,int focus){
        if(motion<0||motion>3||focus<0||focus>3)throw new IllegalArgumentException("Invalid lens level");
        if(walkOptics&&(motion!=blur||focus!=iris))generationCut=true;
        blur=motion;iris=focus;
    }
    boolean enabled(){return temporal() || ready || walkOptics;}
    boolean temporal(){return sr!=null && pending==null;}
    int rasterWidth(){return pending!=null?ow:iw;}
    int rasterHeight(){return pending!=null?oh:ih;}
    public String label(){
        if(dirty||lastLabel==null){
            String a=selected<0||wanted!=selected?LABEL[wanted]+"…":LABEL[selected];
            if(selected==MSAA&&outputSamples>0)a="MSAA "+outputSamples+"×";
            if(pending!=null&&wanted>=DLAA)a="MSAA → "+LABEL[wanted];
            String g=requested==1?"выкл.":ready?"×"+fg.factor():"×"+requested+"…";
            lastLabel="F8  "+a+"    F9  Frame Gen "+g
                    +(message.isEmpty()?"":"    "+message);
            dirty=false;
        }
        return lastLabel;
    }
    private void failSR(Throwable e){
        System.err.println("DLSS failed, restoring native MSAA");e.printStackTrace();
        srError=true;badSR=true;wanted=MSAA;message="DLSS недоступен";dirty=true;invalidate();
    }
    private void failFG(Throwable e){
        System.err.println("Frame Generation unavailable");e.printStackTrace();
        fgError=true;badFG=true;requested=1;ready=false;message="Frame Gen недоступен";dirty=true;generationCut=true;
    }
    private void closeSR(){
        if(sr!=null){glFinish();try{sr.close();}catch(RuntimeException|LinkageError e){allowSR=false;failSR(e);}sr=null;}
        badSR=false;
    }
    private void closeFG(){
        if(fg!=null){
            glFinish();
            for(int i=0;i<split.length;i++) if(split[i]!=0){glDeleteFramebuffers(split[i]);split[i]=0;}
            try{fg.close();}catch(RuntimeException|LinkageError e){allowFG=false;failFG(e);}
            fg=null;
        }
        loaded=null;ready=false;generationCut=true;badFG=false;dirty=true;
    }

    private Generator create(Request r){
        Generator out=new WinterUpscale.Generation();
        try{
            out.prepare();
            out.open(r);
            if(out.factor()!=2)throw new IllegalStateException("Frame generation count");
            glFinish();
            return out;
        }catch(RuntimeException|LinkageError failure){
            try{out.close();}catch(RuntimeException|LinkageError e){failure.addSuppressed(e);}
            throw failure;
        }
    }
    private Reconstructor createSR(int width,int height,int aa){
        Reconstructor out=new KnoxNGX(nativeDir);
        try{
            out.open(width,height,SCALE[aa]);return out;
        }catch(RuntimeException|LinkageError failure){
            try{out.close();}catch(RuntimeException|LinkageError e){failure.addSuppressed(e);}
            throw failure;
        }
    }
    private void loaded(AutoCloseable result){
        if(result instanceof Reconstructor r){
            sr=r;iw=sr.width();ih=sr.height();
            System.out.printf("AA %s: %dx%d -> %dx%d%n",LABEL[selected],iw,ih,ow,oh);
        }else install((Generator)result);
    }
    private void failed(Throwable failure){
        if(loadingSR){
            failSR(failure);selected=MSAA;iw=ow;ih=oh;badSR=false;
        }else failFG(failure);
    }
    private void start(Request request){
        loadingSR=request==null;
        job=request;
        final int width=ow,height=oh,aa=selected;
        final boolean reconstruct=loadingSR;
        if(!interactive || !reconstruct){
            try{loaded(reconstruct?createSR(width,height,aa):create(request));}
            catch(RuntimeException|LinkageError e){failed(e);}
            return;
        }
        // D3D11 and NGX creation need no GL context. The first draw on the
        // owning thread registers the interop textures after this task returns.
        invalidate();startedAt=System.nanoTime();framesAt=sceneFrames;dirty=true;
        pending=new FutureTask<>(()->createSR(width,height,aa));
        Thread thread=new Thread(pending,"Knox bar - NGX setup");
        thread.setDaemon(true);thread.start();
        System.out.println("Starting in background: "+(loadingSR?LABEL[aa]:request));
    }
    private void install(Generator generator){
        fg=generator;
        maximum=fg.maximum();
        if(requested==job.factor()&&requested>fg.factor()){
            requested=fg.factor();
            message="Доступно до ×"+maximum;
        }
        loaded=new Request(job.w(),job.h(),job.inputW(),job.inputH(),fg.factor());
        generationCut=true;dirty=true;
    }
    private void collect(boolean wait){
        if(pending==null||!wait&&!pending.isDone())return;
        boolean interrupted=false;
        try{
            while(true){
                try{loaded(pending.get());break;}
                catch(InterruptedException e){interrupted=true;}
            }
        }catch(ExecutionException e){failed(e.getCause());}
        finally{
            pending=null;dirty=true;invalidate();
            System.out.printf("%s setup %.1f ms, %d responsive scene frames%n",loadingSR?"DLSS":"Knox FG",
                    (System.nanoTime()-startedAt)*1e-6,sceneFrames-framesAt);
            if(interrupted)Thread.currentThread().interrupt();
        }
    }
    private boolean matches(){
        return loaded!=null&&loaded.w()==ow&&loaded.h()==oh&&loaded.inputW()==iw&&loaded.inputH()==ih;
    }
    private void configure(int width,int height,boolean focus,long now){
        // An automatic upgrade may finish with the bar already open. Keep the
        // scene and respect any newer AA selection made during the download.
        if(waitingForKit && WinterKit.upgraded){
            waitingForKit=false;
            allowSR=true;
            if(savedAA>=DLAA)requestAA(savedAA);
        }
        collect(false);
        if(badFG)closeFG();
        boolean size=ow!=width||oh!=height;
        if(size){
            if(interactive&&ow!=0)idleAfter=now+300_000_000L;
            ow=width;oh=height;
            freeScene();
        }
        // Stay at native resolution while NGX initializes.
        if(pending!=null){
            if(size)reopen=true;
            ready=false;generationCut=true;
            return;
        }
        // Never rebuild the feature at every intermediate pixel of a resize.
        boolean resizing=waitForOwner||interactive && (now<idleAfter||width<480||height<270);
        int next=resizing&&wanted>=DLAA?MSAA:wanted;
        if(size||badSR||next!=selected||reopen){
            // Off and MSAA at the same size can share a warm FG session.
            if(size||sr!=null||next>=DLAA||reopen||badSR)closeFG();
            closeSR();selected=next;reopen=false;
            iw=ow;ih=oh;invalidate();dirty=true;
            if(selected>=DLAA){
                start(null);
                if(pending!=null)return;
            }else System.out.printf("AA %s: %dx%d -> %dx%d%n",LABEL[selected],iw,ih,ow,oh);
        }
        if(focus!=lastFocus)invalidate();
        lastFocus=focus;
        boolean run=requested>1&&focus&&!resizing&&allowFG;
        if(fg!=null && (!matches() || run && loaded.factor()!=requested))closeFG();
        if (fg != null && requested == 1) closeFG();
        if(run&&pending==null&&fg==null)start(new Request(ow,oh,iw,ih,requested));
        boolean old=ready;
        ready=run&&fg!=null&&matches()&&requested==loaded.factor()&&!badFG;
        if(ready!=old){generationCut=true;dirty=true;}
    }
    private static int framebuffer(int texture) {
        int fbo=glGenFramebuffers();
        glBindFramebuffer(GL_FRAMEBUFFER,fbo);
        glFramebufferTexture2D(GL_FRAMEBUFFER,GL_COLOR_ATTACHMENT0,GL_TEXTURE_2D,texture,0);
        if(glCheckFramebufferStatus(GL_FRAMEBUFFER)!=GL_FRAMEBUFFER_COMPLETE){
            glDeleteFramebuffers(fbo);throw new IllegalStateException("Frame transfer");
        }
        return fbo;
    }
    static void sampleable(int id){
        int previous=glGetInteger(GL_TEXTURE_BINDING_2D);
        glBindTexture(GL_TEXTURE_2D,id);
        glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MIN_FILTER,GL_LINEAR);
        glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MAG_FILTER,GL_LINEAR);
        glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_WRAP_S,GL_CLAMP_TO_EDGE);
        glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_WRAP_T,GL_CLAMP_TO_EDGE);
        glBindTexture(GL_TEXTURE_2D,previous);
    }
    private void staging(){
        if(sourceFbo==0){
            int previous=glGetInteger(GL_TEXTURE_BINDING_2D);
            sourceTexture=glGenTextures();
            glBindTexture(GL_TEXTURE_2D,sourceTexture);
            glTexImage2D(GL_TEXTURE_2D,0,GL_RGBA8,ow,oh,0,GL_RGBA,GL_UNSIGNED_BYTE,0L);
            glBindTexture(GL_TEXTURE_2D,previous);
            sampleable(sourceTexture);
            sourceFbo=framebuffer(sourceTexture);
        }
        for(int i=0;i<fg.factor()-1;i++)if(split[i]==0)split[i]=framebuffer(fg.generated(i));
    }
    private void freeScene(){
        if(sourceFbo!=0)glDeleteFramebuffers(sourceFbo);
        if(sourceTexture!=0)glDeleteTextures(sourceTexture);
        sourceFbo=sourceTexture=0;
    }
    static void copy(int image,int target,int w,int h){
        glCopyImageSubData(image,GL_TEXTURE_2D,0,0,0,0,target,GL_TEXTURE_2D,0,0,0,0,w,h,1);
    }
    private static float halton(int i,int base) {
        float sum=0,unit=1f/base;
        while(i>0){sum+=(i%base)*unit;i/=base;unit/=base;}
        return sum-.5f;
    }

    // The raster camera shifts in pixels. The two clip transforms and all motion
    // use unshifted projections. Hardware depth is in [0,1] in both APIs.
    void project(Matrix4f projection,Matrix4f view,Vector3f eye,float zNear,float zFar,int light,float time){
        if(!enabled())return;
        near=zNear;far=zFar;fovY=2f*(float)Math.atan(1f/projection.m11());
        float aspect=(float)ow/oh;
        if(temporal())projection.setPerspective(fovY,aspect,near,far);
        plain.setPerspective(fovY,aspect,near,far,true);
        plain.mul(view,current);
        current.invert(inv);
        float dot=-(forward.x*view.m02()+forward.y*view.m12()+forward.z*view.m22());
        resetFrame=forget||priorLight!=light||oldTime<0||time<oldTime||time-oldTime>.18f
                ||eye.distanceSquared(priorEye)>.42f||dot<.86f||Math.abs(fovY-previousLens)>.22f;
        if(resetFrame){
            sequence=0;previous.set(current);clipToPrevious.identity();resets++;
        }else previous.mul(inv,clipToPrevious);
        previousLens=fovY;priorLight=light;oldTime=time;priorEye.set(eye);
        forward.set(-view.m02(),-view.m12(),-view.m22());
        offsetX=offsetY=0;
        if(temporal()){
            int cycle=Math.max(8,Math.round(8f*ow/iw*oh/ih));
            sequence=sequence%cycle+1;
            offsetX=halton(sequence,2);offsetY=halton(sequence,3);
            projection.m20(-2*offsetX/iw).m21(-2*offsetY/ih);
        }
        plain.get(transforms,0);
        plain.invert(toDevice).get(transforms,16);
        clipToPrevious.get(transforms,32);
        clipToPrevious.invert(work).get(transforms,48);
        camera[0]=eye.x;camera[1]=eye.y;camera[2]=eye.z;
        camera[3]=view.m01();camera[4]=view.m11();camera[5]=view.m21();
        camera[6]=view.m00();camera[7]=view.m10();camera[8]=view.m20();
        camera[9]=forward.x;camera[10]=forward.y;camera[11]=forward.z;
        forget=false;
    }

    private int depth,motion;
    int resolve(int source,int z,int velocity){
        depth=z;motion=velocity;
        previous.set(current);
        if(temporal()){
            try{
                int display=sr.resolve(this,source,z,velocity);
                if(display!=source)reconstructions++;
                return display;
            }catch(RuntimeException|LinkageError failure){failSR(failure);}
        }
        return source;
    }

    public void draw(KnoxBarFrame frame,float time,int width,int height,boolean focus){
        begin(frame,width,height,focus);
        try {
            frame.begin();
            frame.end(time);
            finish(frame);
        } finally {
            restore();
        }
    }

    void begin(KnoxBarFrame frame,int width,int height,boolean focus){
        long now=System.nanoTime();
        if(width<2||height<2)throw new IllegalArgumentException("Invalid framebuffer");
        callerDraw=glGetInteger(GL_DRAW_FRAMEBUFFER_BINDING);
        callerRead=glGetInteger(GL_READ_FRAMEBUFFER_BINDING);
        if(lastScene!=0&&interactive&&now-lastScene>175_000_000L)invalidate();
        frameMs=lastScene==0||!interactive?16.667f:Math.max(1f,Math.min(150f,(now-lastScene)*1.e-6f));
        lastScene=now;
        configure(width,height,focus,now);
        presentation=0;
        if(ready){
            try{staging();}
            catch(RuntimeException|LinkageError e){failFG(e);}
        }
        glBindFramebuffer(GL_FRAMEBUFFER,ready?sourceFbo:callerDraw);
        glViewport(0,0,width,height);
        frame.neural=this;
        boolean optics=frame.inWalk()&&(blur>0||iris>0);
        if(optics!=walkOptics){walkOptics=optics;invalidate();}
    }

    void finish(KnoxBarFrame frame){
        sceneFrames++;
        if(outputSamples!=frame.rasterSamples()){outputSamples=frame.rasterSamples();dirty=true;}
        if(frame.failure()!=null)throw new IllegalStateException(frame.failure());
        if(ready){
            if(!badSR&&!reopen){
                boolean reset=generationCut||resetFrame;
                try{
                    fg.generate(this,sourceTexture,depth,motion,reset);generations++;
                    generationCut=false;
                    if(!reset){presentation=fg.factor()-1;interpolated+=presentation;}
                }catch(RuntimeException|LinkageError e){failFG(e);}
            }
            // The game draws its menu on top of the original full-resolution
            // scene. Keep a clean copy until the game's presentation callback.
            if(inGame)WinterPresent.checkpoint(this,6);
            transfer(sourceFbo);
        }
        restore();
    }

    void restore() {
        glBindFramebuffer(GL_DRAW_FRAMEBUFFER,callerDraw);
        glBindFramebuffer(GL_READ_FRAMEBUFFER,callerRead);
    }
    private void transfer(int fbo){
        boolean scissor=glIsEnabled(GL_SCISSOR_TEST);
        if(scissor)glDisable(GL_SCISSOR_TEST);
        glBindFramebuffer(GL_READ_FRAMEBUFFER,fbo);
        glBindFramebuffer(GL_DRAW_FRAMEBUFFER,callerDraw);
        glBlitFramebuffer(0,0,ow,oh,0,0,ow,oh,GL_COLOR_BUFFER_BIT,GL_NEAREST);
        glBindFramebuffer(GL_READ_FRAMEBUFFER,callerRead);
        if(scissor)glEnable(GL_SCISSOR_TEST);
    }
    // Clean scene and intermediate images for the menu compositor. The
    // game's own swap presents the first finished image of each group.
    int imageTexture(int index) {
        if (!ready || index < 0 || index > presentation) throw new IllegalStateException("Frame unavailable");
        return index == presentation ? sourceTexture : fg.generated(index);
    }
    void stopGeneration(Throwable error) {
        presentation = 0;
        failFG(error);
    }
    public int imageFbo(int index){
        if(index<0||index>presentation)throw new IllegalArgumentException("Image "+index);
        return index<presentation?split[index]:ready?sourceFbo:callerDraw;
    }
    public void show(int index){
        if(ready)transfer(imageFbo(index));
    }
    public String summary(){
        return String.format(Locale.ROOT,"AA=%s (%dx%d -> %dx%d) FG=%dx scene=%d DLSS=%d FG calls=%d extra=%d resets=%d",
                LABEL[selected],iw,ih,ow,oh,activeFactor(),sceneFrames,reconstructions,generations,interpolated,resets);
    }
    @Override public void close(){
        collect(true);closeFG();closeSR();freeScene();
        presentation=0;
    }
}
