package knox.java;

import static org.lwjgl.opengl.GL33.*;

import java.io.File;
import java.io.IOException;
import java.nio.ByteBuffer;
import java.nio.FloatBuffer;
import java.nio.IntBuffer;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.util.ArrayList;
import java.util.concurrent.Future;
import java.util.Arrays;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

import org.joml.Matrix3f;
import org.joml.Matrix4f;
import org.joml.Vector3f;
import org.lwjgl.BufferUtils;
import org.lwjgl.opengl.GL;
import org.lwjgl.opengl.GL11;

/**
 * The winter bar's own frame (the author, 2026-10-31: "РјР°РєСЃРёРјР°Р»СЊРЅРѕ РєСЂСѓС‚Рѕ Рё РїСЂР°РІРёР»СЊРЅРѕ
 * РѕСЃРІРµС‰РµРЅР°"; stages 2-5 of the plan). The game's shaders can't do what it asks, so the room
 * is drawn here: real shadows from the blizzard's light through the three openings, shafts
 * of light in the air by the same shadows, AO, glow, the mockup's picture. The heroes the
 * game draws go into this same frame, between begin() and end().
 *
 * Nothing of the game in here: tools\barframe runs this very code on the video card without
 * the game, takes the time and the picture. The game's side is KnoxBarLua.
 */
public final class KnoxBarFrame {
    /** Where the files are: in the game, through its file system. */
    public interface Source {
        /** The file, or null if there is none. */
        File file(String relative);
    }

    public static final float U = 1f / 1.22f;   // scene units in a metre

    // what moves on its own
    public static final int STILL = 0, DOOR = 1, LAMP = 2, PAPER = 3, NEEDLE = 4, PAGE = 5, GARLAND = 6, SWITCH = 7, PENCIL = 8, PINNED = 9, BOTTLE = 10, SWAG = 11, FAN = 12;
    // 21 Dec, author. The 06.8 needle starts at 108 mm, dial glass spans 41.5..158.5 mm.
    private static final float NEEDLE_FROM = -.060f * U, NEEDLE_SPAN = .104f * U;

    // --- the light, the mockup's (bar_final): one direction, three openings
    private static final Vector3f DIR = new Vector3f(0.17f, -0.42f, 1f).normalize();
    private static final float WALL_Z = -8f * U;
    private static final float SPLIT_A = -0.25f * U, SPLIT_B = 2.85f * U;
    private static final float[] SKY = {0x87 / 255f, 0xa9 / 255f, 0xbb / 255f};
    private static final float[] OPEN_POWER = {2.4f, 3.3f, 4.2f};
    private static final float[] AIR_POWER = {0.42f * 1.4f, 0.26f * 1.4f, 0.3f * 1.4f};
    private static final float[] AIR_COLOR = {0x9c / 255f, 0xbc / 255f, 0xcc / 255f};
    private static final float[] MOTE_COLOR = {0xcf / 255f * 0.35f, 0xe2 / 255f * 0.35f, 0xea / 255f * 0.35f};
    private static final float[] HEMI_SKY = {0x46 / 255f * 0.22f, 0x60 / 255f * 0.22f, 0x6e / 255f * 0.22f};
    private static final float[] HEMI_GROUND = {0x07 / 255f * 0.22f, 0x09 / 255f * 0.22f, 0x0a / 255f * 0.22f};
    // the light off the lit floor, in metres: x y z, strength, reach
    private static final float[][] FILLS = {
        {-1.2f, 0.25f, -5.4f, 0.55f, 4.5f}, {1.7f, 0.25f, -4.4f, 0.7f, 5f}, {3.9f, 0.25f, -6f, 0.9f, 5f},
        {0.3f, 0.35f, -2f, 0.4f, 4.5f}, {-1.6f, 2.6f, -1.4f, 0.35f, 5.5f}, {-1.9f, 1.9f, 1.9f, 0.28f, 3.6f},
        {-3.1f, 1.4f, -6f, 0.5f, 3f},
        // (the storm's light over what lies knocked over on the left: the author, 2026-11-02)
        {-4.1f, 1.7f, -0.7f, 0.5f, 3.2f},
    };
    private static final int DOOR_FILL = 2;
    private static final float[] FILL_COLOR = {0x6f / 255f, 0x98 / 255f, 0xad / 255f};
    // what shines back at the sky (room.frag), the model's name's: 0 for most
    private static final Map<String, Float> GLOSS = new HashMap<>();
    static {
        GLOSS.put("KnoxMenuBar.CounterTop", 0.45f);
        GLOSS.put("KnoxMenuBar.Whiskey", 0.8f);
        GLOSS.put("KnoxMenuBar.CounterThings", 0.5f);
        GLOSS.put("KnoxMenuBar.SmokerThings", 0.5f);
        GLOSS.put("KnoxMenuBar.Jukebox", 0.5f);
        GLOSS.put("KnoxMenuBar.Lamp", 0.35f);
        GLOSS.put("KnoxMenuBar.Radio", 0.25f);
        GLOSS.put("KnoxMenuBar.Floor", 0.12f);
        GLOSS.put("KnoxMenuBar.Trash", 0.05f);
        // Negative gloss marks the small tree lights, including on legacy GL.
        GLOSS.put("KnoxMenuBar.HolidayFir", -.125f);
        GLOSS.put("KnoxMenuBar.RearFloor", 0.12f);
        GLOSS.put("KnoxMenuBar.Keeper", 0.32f);
        GLOSS.put("KnoxMenuBar.KeeperArt", 0.11f);
        GLOSS.put("KnoxMenuBar.Service", 0.27f);
        GLOSS.put("KnoxMenuBar.ServiceArt", 0.14f);
        GLOSS.put("KnoxMenuBar.Sides", 0.12f);
    }

    // the game's, for the heroes' depth (knoxBarEnd gives the scene this near plane); near the eye for
    // the narrator's arm before it (KnoxBite; 0.5 was the game's - the author, 2026-11-02)
    static final float NEAR = 0.1f;
    private static final float FAR = 200f;
    private static final int STRIDE = 12;
    private static final int POINT_SPRITE = 0x8861;
    private static final int MOTES = 3200;

    private static final class Prop {
        String model;
        float x, y, z, rx, ry, rz, sx, sy, sz, r, g, b;
        int moves;
    }

    private static final class ModelFile {
        String mesh, texture;
        boolean glass;
    }

    static final class Part {
        java.util.BitSet tumblers;
        final Matrix4f mvLast=new Matrix4f();
        float mvLift,mvPhase,mvAngle,mvLag;
        boolean mvSeen,mvHeld;
        int mvBuffer;
        byte[] finish;
        final Vector3f bounds = new Vector3f();
        float extent;
        final Vector3f lampCenterT=new Vector3f();
        FaceDataT faceDataT,faceDataVT;
        FaceListsT uploadT;
        int faceVaoT;
        boolean propT,depthSolidT;
        int surfaceT;
        BatchesT batchesT;
        BoxT localT,worldT;
        boolean onScreenT=true;
        int pointsIndex, serviceIndex, serviceCount;
        int varnishIndex, varnishCount;
        int[] limit = new int[151], limitV;
        int indexV;
        boolean hidden;
        boolean outside;
        String texture;
        boolean glass;
        int moves;
        final Matrix4f base = new Matrix4f();
        final Matrix4f now = new Matrix4f();
        final Matrix3f normalNow = new Matrix3f();
        float seed;
        // a loose sheet (PAPER): its length along x, how high the draft lifts it now, the ripple's phase
        float length, lift, phase;
        WindLitter.Sheet paperVI;
        // a journal's page (PAGE): since when it turns (-1: it lies, not drawn), its angle, the free edge's lag
        float pageFrom = -1f, pageAngle, pageLag, carriedSnow, carriedWet;
        float[] data;
        int size;
        int[] indices;
        int indexCount;
        int vao, vbo, ibo;
        int textureId;

        void grow(int more) {
            if (data == null) data = new float[Math.max(4096, more)];
            else if (size + more > data.length) data = Arrays.copyOf(data, Math.max(data.length * 2, size + more));
        }

        void growIndex(int more) {
            if (indices == null) indices = new int[Math.max(4096, more)];
            else if (indexCount + more > indices.length) indices = Arrays.copyOf(indices, Math.max(indices.length * 2, indexCount + more));
        }
    }

    private static final class Program {
        int id; String vert,frag;
        HashMap<String, Integer> uniforms = new HashMap<>();

        Program(int id) {
            this.id = id;
        }

        int u(String name) {
            Integer at = uniforms.get(name);
            if (at == null) {
                at = glGetUniformLocation(id, name);
                uniforms.put(name, at);
            }
            return at;
        }
    }

    private final Source source;
    // Author 16 Dec 2026. A fallback instance uses the original shaders and geometry.
    final boolean classic;
    private final WinterUpload staging = new WinterUpload();
    private WinterAssets winterFiles;
    private int seed;
    private final ArrayList<Prop> props = new ArrayList<>();
    private final ArrayList<Part> still = new ArrayList<>();
    private final ArrayList<Part> moving = new ArrayList<>();
    private final HashMap<String, KnoxBarMesh.Picture> pictures = new HashMap<>();
    private final HashMap<String, Integer> textures = new HashMap<>();
    private final HashMap<String, String> shaderText = new HashMap<>();
    private final ArrayList<Integer> allBuffers = new ArrayList<>();

    private float[] camera = {32, -3.4f * U, 1.95f * U, 3.9f * U, -1f * U, 1.25f * U, -5f * U};
    // (where the menu looks from and how: the depth of the dead outside is as from there, tone.frag)
    private static final Vector3f HOME_EYE = new Vector3f(-3.4f * U, 1.95f * U, 3.9f * U);
    private static final Vector3f HOME_DIR = new Vector3f(2.4f, -0.7f, -8.9f).normalize();
    private volatile boolean high = true;
    private volatile float needleTarget = (float) Math.random();
    private float needleNow = needleTarget, needleTime;
    private volatile String failure;

    private boolean glReady, released;
    private WinterCompile pending;
    private int width, height, builtQuality = -1;
    private Program pRoom, pGlass, pShadow, pSky, pAo, pBlur, pAir, pTone, pMotes, pBloomDown, pBloomUp, pFinal, pWalker, pEmber, pBulb, pSnow, pPuff, pFocus, pDof;
    private int noMeshVao;
    // the shadow map: the still room once, each frame that and what moves
    private int shadowW, shadowH, shadowStatic, shadowNow, shadowStaticFbo, shadowNowFbo;
    private boolean shadowBuilt;
    private final Matrix4f lightMatrix = new Matrix4f();
    private float shadowDepthRange, shadowUvX, shadowUvY;
    // the frame
    private int samples;
    // The same reconstruction pass serves the game and the offline viewer.
    Neural neural;
    public int rasterSamples(){return samples;}
    public int motionTexture(){return mvImage;}
    public int motionDepth(){return mvZ;}
    private boolean builtMS;
    private float oldBias;
    private void textureDetail(){
        float bias=neural!=null&&neural.temporal()?(float)(Math.log((double)width/neural.ow)/Math.log(2.0))-.9f:0;
        if(oldBias==bias)return;
        // Only the scene's material textures, never shadow maps or reconstruction targets.
        int unit=glGetInteger(GL_ACTIVE_TEXTURE);
        glActiveTexture(GL_TEXTURE0+12);
        int prior=glGetInteger(GL_TEXTURE_BINDING_2D);
        for(int tex:textures.values())if(tex!=0){
            glBindTexture(GL_TEXTURE_2D,tex);
            glTexParameterf(GL_TEXTURE_2D,GL_TEXTURE_LOD_BIAS,bias);
        }
        glBindTexture(GL_TEXTURE_2D,prior);glActiveTexture(unit);oldBias=bias;
    }
    WinterMotion actorMotion;
    private Program mvSkin,mvStatic,mvParts,oneTone,oneToneIII,oneToneIV,oneGather;
    private Program singleProgram(String name){
        String source=shaderText.get(name+".frag");
        if(source==null||!source.contains("sampler2DMS"))throw new IllegalStateException("Sampler in "+name);
        return installIV("one-"+name,"quad.vert",source.replace("sampler2DMS","sampler2D"));
    }
    private void freeMotionPrograms(){
        for(Program p:new Program[]{mvSkin,mvStatic,mvParts,oneTone,oneToneIII,oneToneIV,oneGather,rangePass,irisPass,shutterPass})
            if(p!=null)glDeleteProgram(p.id);
    }
    private int mvFbo,mvImage,mvZ;
    private boolean mvCapsules;
    private int capsuleIndex,oldCount;
    private final ArrayList<Matrix4f> oldCapsules=new ArrayList<>();
    private final float[] oldWire=new float[4],oldSide=new float[4];
    private float oldTailX,oldTailY;

    private String velocitySource(String file) throws IOException {
        return winterFiles.text("dlss",file);
    }
    private void velocityPrograms(){
        try{
            // A one-sample multisample texture can actually have two samples.
            // Use true 2D textures for all modes except the original MSAA.
            oneTone=singleProgram("tone");oneToneIII=singleProgram("tone3");
            oneToneIV=singleProgram("tone4");oneGather=singleProgram("gather4");
            String room=shaderText.get("room.vert");
            int sway=room.indexOf("vec3 sway("),end=room.indexOf("out vec3 vNormal;",sway);
            int shape=room.indexOf("vec3 p = aPos;"),finish=room.indexOf("vec4 w = uModel",shape);
            if(sway<0||end<=sway||shape<0||finish<=shape)throw new IOException("Room vertex contract changed");
            String oldSway=room.substring(sway,end).replace("sway(","oldSway(")
                .replace("uTail","oldTail").replace("uSwag","oldSwag");
            String oldShape=room.substring(shape,finish).replace("aPos;","uDeformed ? oldPos : aPos;")
                .replace("sway(","oldSway(").replace("uTail","oldTail")
                .replace("uPage","oldPage").replace("uFlutter","oldFlutter");
            String prev=velocitySource("object.vert.inc").replace("// @prior_sway",oldSway)
                .replace("// @prior_shape",oldShape);
            shaderText.put("previous.vert",room.replace("void main()",prev+"\nvoid main()")
                .replace("gl_Position = uViewProj * w;","historyClip=earlier(); gl_Position = uViewProj * w;"));
            shaderText.put("previous.frag",velocitySource("object.frag"));
            shaderText.put("reproject.frag",velocitySource("reproject.frag"));
            mvStatic=program("quad.vert","reproject.frag");
            rangePass=lensProgram("walk_range.frag");
            irisPass=lensProgram("walk_iris.frag");
            shutterPass=lensProgram("walk_shutter.frag");
            mvParts=program("previous.vert","previous.frag");
            if(actorMotion!=null){
                shaderText.put("skin-motion.vert",WinterMotion.VERTEX);
                shaderText.put("skin-motion.frag",WinterMotion.FRAGMENT);
                mvSkin=program("skin-motion.vert","skin-motion.frag");
            }
        }catch(IOException e){throw new IllegalStateException(e);}
    }
    private void freeVelocity(){
        releaseLens();
        if(mvFbo!=0)glDeleteFramebuffers(mvFbo);
        if(mvZ!=0)glDeleteTextures(mvZ);
        if(mvImage!=0)glDeleteTextures(mvImage);
        mvFbo=mvImage=mvZ=0;
        oldCount=0;
    }
    private void velocityTargets(){
        if(mvFbo!=0)return;
        glActiveTexture(GL_TEXTURE0+13);
        mvZ=target(GL_R32F,width,height,GL_RED,GL_FLOAT,GL_NEAREST);
        mvImage=target(GL_RG16F,width,height,GL_RG,GL_HALF_FLOAT,GL_NEAREST);
        mvFbo=colorFbo(mvZ);
        glFramebufferTexture2D(GL_FRAMEBUFFER,GL_COLOR_ATTACHMENT1,GL_TEXTURE_2D,mvImage,0);
        glDrawBuffers(new int[]{GL_COLOR_ATTACHMENT0,GL_COLOR_ATTACHMENT1});
        check("DLSS depth and motion");
        glBindTexture(GL_TEXTURE_2D,0);
    }
    private void velocityCommon(Program p){
        glUniform2f(p.u("uTexel"),1f/width,1f/height);
        glUniform2f(p.u("uShift"),neural.offsetX,neural.offsetY);
        glUniform1i(p.u("uCut"),neural.resetFrame?1:0);
    }
    private void keepShape(Part p){
        if(p.mvBuffer==0){
            p.mvBuffer=glGenBuffers();allBuffers.add(p.mvBuffer);
            glBindBuffer(GL_ARRAY_BUFFER,p.mvBuffer);
            glBufferData(GL_ARRAY_BUFFER,p.size*4L,GL_DYNAMIC_COPY);
            glVertexAttribPointer(5,3,GL_FLOAT,false,STRIDE*4,0);
            glEnableVertexAttribArray(5);
        }
        glBindBuffer(GL_COPY_READ_BUFFER,p.vbo);
        glBindBuffer(GL_COPY_WRITE_BUFFER,p.mvBuffer);
        glCopyBufferSubData(GL_COPY_READ_BUFFER,GL_COPY_WRITE_BUFFER,0,0,p.size*4L);
    }
    private void velocityPart(Part p){
        Program s=mvParts;
        boolean paper=p.moves==PAPER||p.moves==PINNED;
        boolean page=p.moves==PAGE;
        boolean wire=p.moves==GARLAND||p.moves==SWAG;
        boolean last=p.mvSeen&&!neural.resetFrame;
        glBindVertexArray(p.vao);
        bindTexture(12,p.textureId==0?white1:p.textureId);
        uniform(s.u("uModel"),p.now);
        uniform(s.u("uPrevModel"),last?p.mvLast:p.now);
        glUniform1i(s.u("uDeformed"),last&&p.mvBuffer!=0?1:0);
        if(paper){
            glUniform3f(s.u("uFlutter"),p.lift,p.phase,p.length);
            glUniform3f(s.u("oldFlutter"),last?p.mvLift:p.lift,last?p.mvPhase:p.phase,p.length);
        }
        if(page){
            glUniform3f(s.u("uPage"),p.pageAngle,p.pageLag,p.length);
            glUniform3f(s.u("oldPage"),last?p.mvAngle:p.pageAngle,last?p.mvLag:p.pageLag,p.length);
        }
        if(wire){
            swayOn(s,p);
            glUniform4fv(s.u("oldSwag"),last?oldWire:swag);
            glUniform4fv(s.u("oldSwagSide"),last?oldSide:swagSide);
            glUniform3f(s.u("oldTail"),last?oldTailX:tailOut,last?oldTailY:tailSide,1f);
        }
        // Preserve transform history even for a frame spent outside the frustum.
        if(!haveListsT||p.onScreenT)glDrawElements(GL_TRIANGLES,p.indexCount,GL_UNSIGNED_INT,0);
        if(p.moves==WindModel.MOVE)keepShape(p);
        else if(p.moves>=PLUSH && (grip!=null||p.mvHeld)){
            keepShape(p);p.mvHeld=grip!=null;
        }else if(p.moves>=PLUSH&&p.mvBuffer==0)keepShape(p);
        if(paper){
            glUniform3f(s.u("uFlutter"),0,0,0);glUniform3f(s.u("oldFlutter"),0,0,0);
            p.mvLift=p.lift;p.mvPhase=p.phase;
        }
        if(page){
            glUniform3f(s.u("uPage"),0,0,0);glUniform3f(s.u("oldPage"),0,0,0);
            p.mvAngle=p.pageAngle;p.mvLag=p.pageLag;
        }
        if(wire){swayOff(s,p);glUniform3f(s.u("oldTail"),0,0,0);}
        p.mvLast.set(p.now);p.mvSeen=true;
    }
    private void velocityCapsule(){
        if(capsuleIndex>=oldCapsules.size())oldCapsules.add(new Matrix4f());
        Matrix4f before=oldCapsules.get(capsuleIndex);
        boolean good=capsuleIndex<oldCount && !neural.resetFrame &&
            Math.abs(capsule.m30()-before.m30())<.6f && Math.abs(capsule.m32()-before.m32())<.6f;
        uniform(mvParts.u("uPrevModel"),good?before:capsule);
        before.set(capsule);
        capsuleIndex++;
    }

    private int reconstruct(int source){
        if(neural==null||!neural.enabled())return source;
        velocityTargets();
        glBindFramebuffer(GL_FRAMEBUFFER,mvFbo);
        glViewport(0,0,width,height);
        glDisable(GL_DEPTH_TEST);glDisable(GL_BLEND);glDepthMask(false);
        glUseProgram(mvStatic.id);velocityCommon(mvStatic);
        uniform(mvStatic.u("uToPrevious"),neural.clipToPrevious);
        feed(mvStatic,11,depthTex,"uSceneZ");
        glBindVertexArray(noMeshVao);
        glDrawArrays(GL_TRIANGLES,0,3);
        if(mvSkin!=null && actorMotion.captured!=0 && !neural.resetFrame){
            // Preserve the full-precision depth attachment from the first draw.
            glColorMaski(0,false,false,false,false);
            glUseProgram(mvSkin.id);
            velocityCommon(mvSkin);
            glUniform1i(mvSkin.u("uSceneZ"),11);
            glUniform1i(mvSkin.u("uPose"),12);
            actorMotion.draw(mvSkin.u("uNow"),mvSkin.u("uLast"),mvSkin.u("uRange"),mvSkin.u("uOldShift"));
            glColorMaski(0,true,true,true,true);
            glBindVertexArray(noMeshVao);
        }
        bindTexture(11,0);

        // Only moving geometry needs a second draw. Keep the resolved depth read-only
        // so hidden parts cannot paint vectors through the counter or the hands.
        glFramebufferTexture2D(GL_FRAMEBUFFER,GL_DEPTH_ATTACHMENT,GL_TEXTURE_2D,depthTex,0);
        glEnable(GL_DEPTH_TEST);glDepthFunc(GL_LEQUAL);
        useRoom(mvParts);velocityCommon(mvParts);
        uniform(mvParts.u("uPrevious"),neural.previous);
        int read=glGetInteger(GL_COPY_READ_BUFFER),write=glGetInteger(GL_COPY_WRITE_BUFFER);
        for(int i=0;i<moving.size();i++){
            Part p=moving.get(i);
            if(p.hidden||p.glass||(p.moves==PAGE&&p.pageFrom<0f)||(p.moves==PENCIL&&pencilGone)||
                (p.moves==BOTTLE&&bottleGone)){
                p.mvSeen=false;continue;
            }
            velocityPart(p);
        }
        glBindBuffer(GL_COPY_READ_BUFFER,read);glBindBuffer(GL_COPY_WRITE_BUFFER,write);
        System.arraycopy(swag,0,oldWire,0,4);System.arraycopy(swagSide,0,oldSide,0,4);
        oldTailX=tailOut;oldTailY=tailSide;
        glUniform1i(mvParts.u("uDeformed"),0);
        capsuleIndex=0;
        mvCapsules=true;
        bindTexture(12,white1);
        if(standInsShown)for(int i=0;i<HEROES;i++)
            drawCapsules(mvParts,heroCaps,i*CAPSULES*CAPSULE,heroCount[i],null,false);
        drawWalkers(mvParts,false);
        mvCapsules=false;oldCount=capsuleIndex;
        if(winter())flakesVI(true);
        glDisable(GL_DEPTH_TEST);
        glFramebufferTexture2D(GL_FRAMEBUFFER,GL_DEPTH_ATTACHMENT,GL_TEXTURE_2D,0,0);
        glBindVertexArray(noMeshVao);
        glBindFramebuffer(GL_FRAMEBUFFER,0);
        mark("motion");
        WinterPresent.checkpoint(neural, 3);
        int result=neural.resolve(source,mvZ,mvImage);
        mark("reconstruct");
        WinterPresent.checkpoint(neural, 4);
        return result;
    }

// Walking only (author, 15 Dec 2026). Never feed a softened image back to
    // reconstruction, metering or the menu inspection camera.
    boolean inWalk(){return walking;}
    private Program rangePass,irisPass,shutterPass;
    private final int[] lensTex=new int[4],lensFbo=new int[4];
    private int lensW,lensH,rangeIndex;
    private boolean rangeValid;
    private Program lensProgram(String name)throws IOException{
        String lens=velocitySource(name);
        if("walk_range.frag".equals(name)){
            lens=lens.replace("void main(){",studyText("through.glsl")+"\nvoid main(){")
                .replace("float target=clamp(d[4],.045,5.);","float target=throughSash(clamp(d[4],.045,5.),vec2(uPixel.x/uPixel.y,1.));");
        }
        shaderText.put(name,lens);
        return program("quad.vert",name);
    }
    private void releaseLens(){
        for(int i=0;i<4;i++){
            if(lensFbo[i]!=0)glDeleteFramebuffers(lensFbo[i]);
            if(lensTex[i]!=0)glDeleteTextures(lensTex[i]);
            lensFbo[i]=lensTex[i]=0;
        }
        rangeValid=false;
    }
    private void lensTarget(int index){
        if(lensTex[index]!=0)return;
        glActiveTexture(GL_TEXTURE0+13);
        lensTex[index]=index<2?target(GL_R32F,1,1,GL_RED,GL_FLOAT,GL_NEAREST)
                :target(GL_RGBA16F,lensW,lensH,GL_RGBA,GL_HALF_FLOAT,GL_LINEAR);
        lensFbo[index]=colorFbo(lensTex[index]);
        check("walk optics");
        glBindTexture(GL_TEXTURE_2D,0);
    }
    private void lensPass(Program p,int index){
        glBindFramebuffer(GL_FRAMEBUFFER,lensFbo[index]);
        glViewport(0,0,index<2?1:lensW,index<2?1:lensH);
        glUseProgram(p.id);
        feed(p,9,mvZ,"uDepth");
        // Dioptres = U / linear depth. Align the depth/velocity taps with the
        // reconstructed (unjittered) image even at a fractional render scale.
        glUniform2f(p.u("uRange"),U/NEAR,U/FAR);
        glUniform2f(p.u("uShift"),neural.offsetX/width,neural.offsetY/height);
        glUniform2f(p.u("uPixel"),1f/lensW,1f/lensH);
    }
    // Read by the offscreen check only.
    private int beforeLens,afterLens;
    public int walkImage(boolean before){return before?beforeLens:afterLens;}
    public int walkFocusTexture(){return rangeValid?lensTex[rangeIndex]:0;}
    private int walkLens(int source,float dt){
        beforeLens=afterLens=source;
        if(watch!=null&&watch.state.phase>0){rangeValid=false;return source;}
        if(!walking||neural==null||neural.iris()==0)rangeValid=false;
        if(!walking||neural==null||(neural.blur()==0&&neural.iris()==0))return source;
        if(lensW!=neural.ow||lensH!=neural.oh){
            releaseLens();lensW=neural.ow;lensH=neural.oh;
        }
        glDisable(GL_BLEND);glDisable(GL_DEPTH_TEST);
        glBindVertexArray(noMeshVao);
        if(neural.iris()>0){
            lensTarget(0);lensTarget(1);lensTarget(2);
            lensPass(rangePass,1-rangeIndex);
            feed(rangePass,10,lensTex[rangeIndex],"uPrevious");
            float ease=!rangeValid||neural.resetFrame?1f:1f-(float)Math.exp(-dt*10f);
            glUniform1f(rangePass.u("uEase"),ease);
            glUniform1f(rangePass.u("uWindow"),throughWindow());
            glDrawArrays(GL_TRIANGLES,0,3);
            rangeIndex=1-rangeIndex;rangeValid=true;
            lensPass(irisPass,2);
            feed(irisPass,8,source,"uScene");
            feed(irisPass,10,lensTex[rangeIndex],"uFocus");
            float zoom=Math.max(.85f,Math.min(1.7f,proj.m11()*.57735f));
            float strength=neural.iris()==1?.54f:neural.iris()==2?1f:1.55f;
            glUniform2f(irisPass.u("uLens"),strength*lensH/1080f,zoom);
            glDrawArrays(GL_TRIANGLES,0,3);
            source=lensTex[2];
        }
        if(neural.blur()>0&&!neural.resetFrame&&dt>0f){
            lensTarget(3);
            lensPass(shutterPass,3);
            feed(shutterPass,8,source,"uScene");
            feed(shutterPass,10,mvImage,"uMotion");
            float strength=neural.blur()==1?.55f:neural.blur()==2?1f:1.6f;
            // Exposure in seconds, independent of extra generated frames.
            glUniform2f(shutterPass.u("uShutter"),.010f*strength/Math.max(.002f,dt),22f*strength*lensH/1080f);
            glDrawArrays(GL_TRIANGLES,0,3);
            source=lensTex[3];
        }
        afterLens=source;
        mark("walk lens");
        return source;
    }

    private int hdrFbo, hdrColor, hdrDepth;
    private int depthFbo, depthTex;
    private int pictureFbo, pictureTex;
    private int aoFbo, aoTex, aoFbo2, aoTex2;
    private int airFbo, airTex, airFbo2, airTex2;
    // the depth of field: the picture made soft off the focus; where the focus is (1/distance, one
    // pixel, this frame's and the last's)
    private int dofFbo, dofTex;
    private final int[] focusFbo = new int[2], focusTex = new int[2];
    private int focusNow;
    private boolean focusFresh = true;
    private volatile float focusU = 0.5f, focusV = 0.5f, focusPower, focusTol = 0.12f, focusDepth;
    private int white1, black1;
    private static final int BLOOM_STEPS = 5;
    private final int[] bloomFbo = new int[BLOOM_STEPS];
    private final int[] bloomTex = new int[BLOOM_STEPS];
    private final int[] bloomW = new int[BLOOM_STEPS];
    private final int[] bloomH = new int[BLOOM_STEPS];

    // what was before us, to give it back
    private int savedDraw, savedRead;
    private final int[] savedViewport = new int[4];
    private final FloatBuffer savedClear = BufferUtils.createFloatBuffer(4);
    private final java.nio.ByteBuffer savedMask = BufferUtils.createByteBuffer(4);
    private boolean began;

    private final FloatBuffer mat4 = BufferUtils.createFloatBuffer(16);
    private final FloatBuffer mat3 = BufferUtils.createFloatBuffer(9);
    private final FloatBuffer lampPos = BufferUtils.createFloatBuffer(24 * 4);
    private final FloatBuffer lampCol = BufferUtils.createFloatBuffer(24 * 3);
    private final Matrix4f proj = new Matrix4f(), view = new Matrix4f(), viewProj = new Matrix4f();
    private final Matrix4f invViewProj = new Matrix4f(), invProj = new Matrix4f();
    private final Matrix4f identity = new Matrix4f();
    private final Matrix3f identity3 = new Matrix3f();
    private final Vector3f eye = new Vector3f(), target = new Vector3f(), up = new Vector3f(0, 1, 0);

    // --- the figures (stage 4, the author 2026-10-31). The heroes are the game's own, drawn into
    // this frame by UI3DScene: here they are only their shadows in the sky's light, capsules laid
    // along their bones each frame (KnoxBarLua.knoxBarHero). The dead walking out in the whiteout
    // are the frame's: the game's walk clip as capsules (tools\barframe\poses.py), grey shapes
    // in the snow seen through the openings.
    public static final int HEROES = 3, CAPSULES = 12, CAPSULE = 7;
    private final float[] heroCaps = new float[HEROES * CAPSULES * CAPSULE];
    private final int[] heroCount = new int[HEROES];
    private boolean standInsShown;
    private final HashMap<String, ArrayList<float[]>> poses = new HashMap<>();
    private final HashMap<String, float[]> cycles = new HashMap<>();
    private ArrayList<float[]>[] walkFrames;
    private float[] walkCycle;
    // z, x to start from (metres), which way along x, the clip's pace, which clip
    private static final float[][] WALKERS = {
        {-11.4f, 0.5f, 1, 0.42f, 0}, {-12.8f, 6.5f, -1, 0.37f, 1}, {-14.6f, -2.5f, 1, 0.34f, 1}, {-16.5f, 9f, -1, 0.4f, 0},
    };
    // (off in the game: the dead are real models there; tools\\barframe has no game to draw them)
    boolean standInWalkers = true;
    private static final float WALK_FROM = -6f, WALK_TO = 10f;
    private static final float[] WALKER_COLOR = {0.42f * 0.36f, 0.46f * 0.36f, 0.49f * 0.36f};
    private Part cylinder, sphere;
    private final Matrix4f capsule = new Matrix4f(), figure = new Matrix4f();
    private final Matrix3f capsuleNormal = new Matrix3f();
    private final Vector3f capA = new Vector3f(), capB = new Vector3f(), capD = new Vector3f();
    private final org.joml.Quaternionf capTurn = new org.joml.Quaternionf();
    // the cigarette's ember: where, and how it glows (-1: none)
    private float emberX, emberY, emberZ, emberGlow = -1, emberShown = 1;

    // --- what lives (stage 5, the author 2026-10-31): the door, the snow blown in, the smoke, the
    // breath are KnoxBarLife's; the snow driven past the openings is the shader's. The wind's clocks:
    // how far it has carried things, so a gust speeds them up instead of throwing them about.
    private final KnoxBarLife baseLife = new KnoxBarLife();
    private KnoxBarLife life = baseLife;
    private final float[] mouths = new float[HEROES * 6];
    private final float[] emberNow = new float[4];
    private float stepTime = -1, windIn, windOut;
    private int puffVao, puffVbo;
    private static final int SNOW = 7000;
    private static final float[] SNOW_COLOR = {0.24f, 0.29f, 0.33f}, SNOW_PALE = {1.1f, 1.16f, 1.2f};
    // by kind (a flake, smoke, breath), onto the picture: in the sky's light, in the room's dark
    private static final float[] PUFF_LIT = {0.75f, 0.85f, 0.92f, 0.42f, 0.47f, 0.52f, 0.42f, 0.47f, 0.52f};
    private static final float[] PUFF_DARK = {0.09f, 0.11f, 0.13f, 0.17f, 0.19f, 0.21f, 0.13f, 0.15f, 0.17f};

    // for tools\barframe: how long each pass takes on the card
    public boolean profile;
    private final int[] queries = new int[80];
    private final String[] queryNames = new String[80];
    private int queryCount;

    public KnoxBarFrame(Source source) {
        this(source, false);
    }

    public KnoxBarFrame(Source source, boolean classic) {
        this.source = source;
        this.classic = classic;
        lighting = classic ? 0 : FULL_VI;
    }

    // Repeatable weather for the offline viewer. A live room uses the normal random stream.
    public void weatherSeed(int value) {
        seed = value;
        resetWeatherVI();
    }

    // ------------------------------------------------------------- the main thread

    /** One thing of the room: a model's name in the bar's list; degrees, scene units. */
    public void prop(String model, float x, float y, float z, float rx, float ry, float rz,
                     float sx, float sy, float sz, float r, float g, float b, int moves) {
        Prop p = new Prop();
        p.model = model;
        p.x = x;
        p.y = y;
        p.z = z;
        p.rx = rx;
        p.ry = ry;
        p.rz = rz;
        p.sx = sx;
        p.sy = sy;
        p.sz = sz;
        p.r = r;
        p.g = g;
        p.b = b;
        p.moves = moves;
        props.add(p);
    }

    /** fov (vertical, degrees), eye x y z, target x y z; on the render thread, kept by reference. */
    public void camera(float[] sevenValues) {
        camera = sevenValues;
    }

    /** High: 4 samples a pixel, the air and the AO. Low: none of them, a smaller shadow map. */
    public void quality(boolean high) {
        this.high = high;
    }

    public String failure() {
        return failure;
    }

    /** Everything from the disk, into memory. Throws what's missing: then the menu stays in the camp. */
    // What's been read, for every next frame, and what the background has read ahead (prepare). The
    // pictures are given up to the video card and freed: one each, read again for the next.
    private static final java.util.concurrent.ConcurrentHashMap<String, String> TEXTS = new java.util.concurrent.ConcurrentHashMap<>();
    private static final java.util.concurrent.ConcurrentHashMap<String, KnoxBarMesh> MESHES = new java.util.concurrent.ConcurrentHashMap<>();
    private static final java.util.concurrent.ConcurrentHashMap<String, KnoxBarMesh.Picture> READY = new java.util.concurrent.ConcurrentHashMap<>();
    private static final java.util.concurrent.atomic.AtomicBoolean PREPARING = new java.util.concurrent.atomic.AtomicBoolean();
    // (how many times it was all forgotten: a read ahead still going then stops, and what it read goes too)
    private static final java.util.concurrent.atomic.AtomicInteger FORGOTTEN = new java.util.concurrent.atomic.AtomicInteger();
    private static final String[] SHADERS = {"room.vert", "room.frag", "glass.frag", "shadow.vert", "shadow.frag", "quad.vert",
        "sky.frag", "ao.frag", "blur.frag", "air.frag", "tone.frag", "motes.vert", "motes.frag",
        "bloom_down.frag", "bloom_up.frag", "final.frag", "walker.frag", "ember.vert", "ember.frag", "bulb.vert", "bulb.frag",
        "snow.vert", "snow.frag", "puff.vert", "puff.frag", "focus.frag", "dof.frag"};

    private static String textOf(Source source, String relative) throws IOException {
        String t = TEXTS.get(relative);
        if (t != null) return t;
        File f = source.file(relative);
        if (f == null || !f.isFile()) throw new IOException("no file " + relative);
        t = new String(Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8);
        TEXTS.put(relative, t);
        return t;
    }

    private static KnoxBarMesh meshOf(File file, String path) throws IOException {
        KnoxBarMesh mesh = MESHES.get(path);
        if (mesh != null) return mesh;
        mesh = KnoxBarMesh.readX(file);
        MESHES.put(path, mesh);
        return mesh;
    }

    /** All the bar's files read ahead, off the main thread; whatever is missing, load() will say. */
    public static void prepare(Source source) {
        if (!PREPARING.compareAndSet(false, true)) return;
        final int gen = FORGOTTEN.get();
        Thread t = new Thread(() -> {
            try {
                for (String name : SHADERS) {
                    if (FORGOTTEN.get() != gen) return;
                    textOf(source, "media/shaders/knoxbar/" + name);
                }
                textOf(source, "media/knox/bar_poses.txt");
                for (String list : new String[] {"media/knox/bar_models.txt", "media/knox/bar_vp.txt"}) {
                    Matcher m = MODEL.matcher(textOf(source, list));
                    while (m.find()) {
                        if (FORGOTTEN.get() != gen) return;
                        String mesh = m.group(2), texture = m.group(3);
                        mesh = "media/models_X/" + mesh + ".x";
                        texture = "media/textures/" + texture + ".png";
                        File meshFile = source.file(mesh), textureFile = source.file(texture);
                        if (meshFile != null && meshFile.isFile() && !"Drift".equals(m.group(1))) meshOf(meshFile, mesh);
                        if (textureFile != null && textureFile.isFile() && !READY.containsKey(texture)) {
                            KnoxBarMesh.Picture p = KnoxBarMesh.picture(textureFile);
                            if (READY.putIfAbsent(texture, p) != null) p.free();
                        }
                    }
                }
            } catch (Throwable e) {
                System.out.println("[Knox] the bar's files ahead: " + e);
            } finally {
                PREPARING.set(false);
                // (the game came in while it read: what it put in after forget() would stay to the game's
                // end - overhaul, 2026-11-04)
                if (FORGOTTEN.get() != gen) clearRead();
            }
        }, "Knox bar files");
        t.setDaemon(true);
        t.setPriority(Thread.MIN_PRIORITY);
        t.start();
    }

    /** Into the game: what was read ahead off the memory. */
    public static void forget() {
        FORGOTTEN.incrementAndGet();
        clearRead();
    }

    private static void clearRead() {
        for (String key : new ArrayList<>(READY.keySet())) {
            KnoxBarMesh.Picture p = READY.remove(key);
            if (p != null) p.free();
        }
        MESHES.clear();
        TEXTS.clear();
    }

    public void load() throws IOException {
        Map<String, ModelFile> list = new HashMap<>();
        readModelList("media/knox/bar_models.txt", "KnoxMenuBar.", list);
        readModelList("media/knox/bar_vp.txt", "KnoxMenuBarVp.", list);
        for (String name : SHADERS) {
            shaderText.put(name, text("media/shaders/knoxbar/" + name));
        }
        readPoses(text("media/knox/bar_poses.txt"));
        // 21 Dec, author. Upload order still follows the first prop using an
        // atlas. Workers only decode CPU data, never touch a GL context or PZ.
        Map<String, Future<KnoxBarMesh.Picture>> jobs = new LinkedHashMap<>();
        boolean loaded = false;
        try {
            for (Prop p : props) {
                ModelFile f = list.get(p.model);
                if (f == null) throw new IOException("no model " + p.model);
                if (pictures.containsKey(f.texture) || jobs.containsKey(f.texture)) continue;
                KnoxBarMesh.Picture ahead = READY.remove(f.texture);
                if (ahead != null) pictures.put(f.texture, ahead);
                else jobs.put(f.texture, KnoxBarMesh.decode(need(f.texture)));
            }
            assemble(list);
            for (var entry : jobs.entrySet()) {
                var job = entry.setValue(null);
                pictures.put(entry.getKey(), KnoxBarMesh.collect(entry.getKey(), job));
            }
            loaded = true;
        } finally {
            // Cancelling a native decode loses its returned pointer. Drain the
            // queue on a missing model/texture before starting the fallback.
            if (!loaded) {
                for (var entry : jobs.entrySet()) if (entry.getValue() != null) {
                    try { KnoxBarMesh.collect(entry.getKey(), entry.getValue()).free(); }
                    catch (IOException | RuntimeException ignored) { /* preserve the original error */ }
                }
                for (KnoxBarMesh.Picture p : pictures.values()) p.free();
                pictures.clear();
            }
        }
    }

    private void assemble(Map<String, ModelFile> list) throws IOException {
        Map<String, KnoxBarMesh> meshes = new HashMap<>();
        Map<String, Part> byTexture = new LinkedHashMap<>();
        Matrix4f m = new Matrix4f();
        Matrix3f n = new Matrix3f();
        Vector3f v = new Vector3f();
        boolean bankBuilt=false;
        for (Prop p : props) {
            boolean bank=p.model.endsWith(".Drift");
            if(bank&&bankBuilt)continue;
            bankBuilt|=bank;
            ModelFile f = list.get(p.model);
            KnoxBarMesh mesh = meshes.get(p.model);
            if (mesh == null) {
                mesh = bank ? SnowBanks.mesh() : meshOf(need(f.mesh), f.mesh);
                meshes.put(p.model, mesh);
            }
            matrixOf(p, m);
            if(bank)m.identity();
            Part part;
            if (p.moves != STILL) {
                part = new Part();
                part.texture = f.texture;
                part.glass = f.glass;
                part.moves = p.moves;
                part.base.set(m);
                part.seed = p.x * 3.1f + p.z * 1.7f;
                moving.add(part);
                m.identity();
            } else {
                // The snow beyond the door shares the atlas but must not shade the three openings.
                boolean outside = "KnoxMenuBar.Yard".equals(p.model) || "KnoxMenuBar.Snowfield".equals(p.model);
                String key = f.texture + (f.glass ? "#" : outside ? "@yard" : "");
                part = byTexture.get(key);
                if (part == null) {
                    part = new Part();
                    part.texture = f.texture;
                    part.glass = f.glass;
                    part.outside = outside;
                    byTexture.put(key, part);
                    still.add(part);
                }
            }
            m.normal(n);
            // The original shader has no occlusion volume for indoor snow.
            float diffuse = classic && bank ? .59f : 1f;
            float gloss = GLOSS.getOrDefault(p.model, 0f);
            int first = part.size / STRIDE;
            int count = mesh.vertices.length / 8;
            part.grow(count * STRIDE);
            // Match grow(): another prop on this atlas usually fits the
            // existing material buffer (audit, 30 Dec 2026).
            int capacity = part.data.length / STRIDE;
            if (part.finish == null) part.finish = new byte[capacity];
            else if (part.finish.length < capacity) part.finish = Arrays.copyOf(part.finish, capacity);
            for (int i = 0; i < count; i++) {
                int at = i * 8;
                part.finish[first+i] = surfaceFinish(p.model, f.texture, mesh.vertices[at+6], mesh.vertices[at+7],mesh.vertices[at],mesh.vertices[at+1],mesh.vertices[at+2],i);
                v.set(mesh.vertices[at], mesh.vertices[at + 1], mesh.vertices[at + 2]);
                m.transformPosition(v);
                part.data[part.size++] = v.x;
                part.data[part.size++] = v.y;
                part.data[part.size++] = v.z;
                v.set(mesh.vertices[at + 3], mesh.vertices[at + 4], mesh.vertices[at + 5]);
                n.transform(v);
                part.data[part.size++] = v.x;
                part.data[part.size++] = v.y;
                part.data[part.size++] = v.z;
                part.data[part.size++] = mesh.vertices[at + 6];
                part.data[part.size++] = mesh.vertices[at + 7];
                part.data[part.size++] = p.r * diffuse;
                part.data[part.size++] = p.g * diffuse;
                part.data[part.size++] = p.b * diffuse;
                part.data[part.size++] = gloss;
                if (p.moves == PAPER || p.moves == PAGE || p.moves == PINNED) part.length = Math.max(part.length, mesh.vertices[at]);
            }
            if(p.model.endsWith(".CounterThings") || p.model.endsWith(".Service")){
                boolean bar=p.model.endsWith(".CounterThings");
                int a=first+(bar?1632:21480), b=first+(bar?3360:22440);
                if(b>first+count)throw new IllegalStateException("Tumbler mesh layout changed");
                if(part.tumblers==null)part.tumblers=new java.util.BitSet();
                part.tumblers.set(a,b);
                Arrays.fill(part.finish,a,b,(byte)5);
            }
            part.growIndex(mesh.indices.length);
            if ("KnoxMenuBar.Clock".equals(p.model) && count == 1488) {
                // The stage clock has two bevelled hands about local (0,0).
                // Leave the dial, bezel and spindle in the static batch.
                Part[] hands = {new Part(), new Part()};
                for (int h = 0; h < hands.length; h++) {
                    int from = 1116 + h * 132;
                    Part hand = hands[h];
                    hand.moves = 14 + h; // minute, hour
                    hand.texture = part.texture;
                    hand.base.set(m);
                    // Align the original long axis with twelve before applying time.
                    hand.seed = (float)(h == 0 ? Math.atan2(-.03936, .02378) : Math.atan2(.02624, -.01968));
                    hand.size = 132 * STRIDE;
                    hand.data = Arrays.copyOfRange(part.data, (first+from)*STRIDE, (first+from+132)*STRIDE);
                    hand.finish = Arrays.copyOfRange(part.finish, first+from, first+from+132);
                    for (int j = 0; j < 132; j++) {
                        System.arraycopy(mesh.vertices, (from+j)*8, hand.data, j*STRIDE, 6);
                        // Clearance when the two hands pass each other.
                        if (h == 0) hand.data[j*STRIDE+2] -= .0015f*U;
                    }
                    hand.growIndex(132);
                    moving.add(hand);
                }
                for (int index : mesh.indices) {
                    if (index >= 1116 && index < 1380) {
                        int h = (index-1116)/132;
                        Part hand = hands[h];
                        hand.indices[hand.indexCount++] = index-1116-h*132;
                    } else part.indices[part.indexCount++] = first + index;
                }
            } else for (int index : mesh.indices) part.indices[part.indexCount++] = first + index;
            if(!classic&&"KnoxMenuBar.Trash".equals(p.model))groupCopies(part,first,part.indexCount-mesh.indices.length);
            if(!classic&&"KnoxMenuBar.Yard".equals(p.model))copyTreePart(part,first,part.indexCount-mesh.indices.length);
        }
        if (!classic) {
            winterFiles = new WinterAssets(need("media/knox/bar_models.txt"), staging);
            buildStreet();
        }
    }

    // 13 Dec, author. The bar owns the GL objects, including both sleeves. Each queued
    // End carries its own pose, so the hero camera and the grip are always the same frame.
    static final int PLUSH = 101, HAND = 103;
    static final class Grip {
        final Matrix4f toy = new Matrix4f(), arms = new Matrix4f();
        final float[][] vertices = new float[5][];
        boolean visible;

        void copy(int slot, float[] from) {
            if (vertices[slot] == null || vertices[slot].length != from.length) vertices[slot] = new float[from.length];
            System.arraycopy(from, 0, vertices[slot], 0, from.length);
        }
    }

    Grip grip;
    private float[] restPlush;
    private PlushSnow plushSnow;
    private void updatePlushSnow(float dt){
        if(plushSnow==null)return;
        Part cap=plushSnow.shell;
        if(windVI.cover()==0)plushSnow.update(0,0,0);
        cap.hidden=!winter()||windVI.cover()==0;
        if(cap.hidden)return;
        int k=BarShelter.cell(-2.50f,.98f);
        // Sample across the toy and the exposed lip in front of it.
        float load=0;
        for(int z=-3;z<=1;z+=2)for(int x=-2;x<=2;x+=2)
            load+=(snowVI.shelves.get((BarShelter.S+k+z*BarShelter.W+x)*4)&255);
        float flux=windVI.flakes*BarWind.ease((windVI.at(.98f)-.26f)/.58f);
        if(grip==null)plushSnow.update(load/(9*255f),flux,dt);
        else{
            cap.now.set(grip.toy);
            cap.now.normal(cap.normalNow);
        }
        if(cap.hidden||cap.indexCount==0)return;
        FloatBuffer data=plushSnow.pose(grip==null?null:grip.vertices[0],restPlush);
        if(data==null)return;
        glBindBuffer(GL_ARRAY_BUFFER,cap.vbo);
        glBufferSubData(GL_ARRAY_BUFFER,(long)data.position()*Float.BYTES,data);
    }
    private boolean restorePlush;

    Part plush() {
        for (Part p : moving) if (p.moves == PLUSH) return p;
        return null;
    }

    void dress(Part[] arms, float[] rest) throws IOException {
        String body = "media/textures/Body/MaleBody01.png";
        String jacket = "media/textures/Clothes/Jacket/Jacket_White.png";
        pictures.put(body, KnoxBarMesh.upright(need(body)));
        pictures.put(jacket, KnoxBarMesh.upright(need(jacket)));
        for (Part p : arms) {
            p.texture = p.moves < HAND + 2 ? body : jacket;
            moving.add(p);
        }
        restPlush = rest;
    }

    private void gripPose(Part p) {
        float[] vertices;
        if (p.moves == PLUSH) {
            if (grip == null) {
                if (!restorePlush) return;
                vertices = restPlush;
                restorePlush = false;
            } else {
                p.now.set(grip.toy);
                vertices = grip.vertices[0];
                restorePlush = true;
            }
        } else {
            p.hidden = grip == null || !grip.visible;
            if (p.hidden) return;
            p.now.set(grip.arms);
            vertices = grip.vertices[1 + p.moves - HAND];
        }
        glBindBuffer(GL_ARRAY_BUFFER, p.vbo);
        glBufferSubData(GL_ARRAY_BUFFER, 0, vertices);
    }

    private static void matrixOf(Prop p, Matrix4f m) {
        m.identity().translate(p.x, p.y, p.z)
            .rotateXYZ((float) Math.toRadians(p.rx), (float) Math.toRadians(p.ry), (float) Math.toRadians(p.rz))
            .scale(p.sx, p.sy, p.sz);
    }

    private File need(String relative) throws IOException {
        File f = source.file(relative);
        if (f == null || !f.isFile()) throw new IOException("no file " + relative);
        return f;
    }

    private String text(String relative) throws IOException {
        return textOf(source, relative);
    }

    private static final Pattern MODEL = Pattern.compile("model\\s+(\\w+)\\s*\\{\\s*mesh\\s*=\\s*([^,\\s]+),\\s*texture\\s*=\\s*([^,\\s]+),\\s*shader\\s*=\\s*(\\w+),");

    /** The poses as capsules (tools\barframe\poses.py): a pose's name again is its clip's next frame. */
    @SuppressWarnings("unchecked")
    private void readPoses(String text) throws IOException {
        ArrayList<float[]> caps = null;
        HashMap<String, ArrayList<ArrayList<float[]>>> read = new HashMap<>();
        for (String line : text.split("\n")) {
            line = line.trim();
            if (line.isEmpty() || line.startsWith("#")) continue;
            String[] w = line.split("\\s+");
            if (w[0].equals("pose")) {
                caps = new ArrayList<>();
                read.computeIfAbsent(w[1], k -> new ArrayList<>()).add(caps);
            } else if (w[0].equals("cycle")) {
                cycles.put(w[1], new float[] {Float.parseFloat(w[2]), Float.parseFloat(w[3])});
            } else if (caps != null && w.length == CAPSULE) {
                float[] c = new float[CAPSULE];
                for (int i = 0; i < CAPSULE; i++) c[i] = Float.parseFloat(w[i]);
                caps.add(c);
            }
        }
        for (Map.Entry<String, ArrayList<ArrayList<float[]>>> e : read.entrySet()) {
            ArrayList<float[]> frames = new ArrayList<>();
            for (ArrayList<float[]> f : e.getValue()) {
                float[] flat = new float[f.size() * CAPSULE];
                for (int i = 0; i < f.size(); i++) System.arraycopy(f.get(i), 0, flat, i * CAPSULE, CAPSULE);
                frames.add(flat);
            }
            poses.put(e.getKey(), frames);
        }
        String[] clips = {"zwalk2", "zwalk3"};
        walkFrames = new ArrayList[clips.length];
        walkCycle = new float[clips.length * 2];
        for (int i = 0; i < clips.length; i++) {
            walkFrames[i] = poses.get(clips[i]);
            float[] c = cycles.get(clips[i]);
            if (walkFrames[i] == null || walkFrames[i].isEmpty() || c == null) throw new IOException("no pose " + clips[i]);
            walkCycle[i * 2] = c[0];
            walkCycle[i * 2 + 1] = c[1];
        }
    }

    /** One of the poses (tools\barframe: the harness's stand-ins), its first frame; null if there's none. */
    public float[] pose(String name) {
        ArrayList<float[]> f = poses.get(name);
        return f == null || f.isEmpty() ? null : f.get(0);
    }

    private void readModelList(String relative, String prefix, Map<String, ModelFile> into) throws IOException {
        Matcher m = MODEL.matcher(text(relative));
        while (m.find()) {
            ModelFile f = new ModelFile();
            String mesh = m.group(2), texture = m.group(3);
            f.mesh = "media/models_X/" + mesh + ".x";
            f.texture = "media/textures/" + texture + ".png";
            f.glass = "knoxBarGlow".equals(m.group(4));
            into.put(prefix + m.group(1), f);
        }
    }

    // ------------------------------------------------------------- the render thread

    /** Into our frame, cleared. The heroes the game draws next land in it. */
    public void begin() {
        if (failure != null || released) return;
        // (no OpenGL 3.3, a Mac: not one call of it - KnoxBarLua.glTooOld, 2026-11-10)
        if (KnoxBarLua.glTooOld()) {
            fail(new IllegalStateException("OpenGL 3.3 is not there"));
            return;
        }
        // (an end() that never came, the game's drawing threw in between: we are still bound,
        // what was saved before stands - QA, 2026-10-31)
        if (!began) {
            savedDraw = glGetInteger(GL_DRAW_FRAMEBUFFER_BINDING);
            savedRead = glGetInteger(GL_READ_FRAMEBUFFER_BINDING);
            glGetIntegerv(GL_VIEWPORT, savedViewport);
        }
        int w = savedViewport[2], h = savedViewport[3];
        if(neural!=null){w=neural.rasterWidth();h=neural.rasterHeight();}
        if (w <= 0 || h <= 0) return;   // (the window minimised: nothing to draw into, nothing wrong)
        try {
            boolean gl = !glReady;
            int quality = high ? 1 : 0;
            boolean targets = w != width || h != height || quality != builtQuality || builtMS!=(neural==null||neural.msaa());
            if (gl || targets) forgetCardErrors();
            if (gl) buildGL();
            if (targets) buildTargets(w, h, quality);
            if (gl || targets) {
                cardOk("the build");
                watchFrames = WATCH_FRAMES;
            }
            glBindFramebuffer(GL_FRAMEBUFFER, hdrFbo);
            boolean scissor = glIsEnabled(GL_SCISSOR_TEST);
            boolean depthMask = glGetBoolean(GL_DEPTH_WRITEMASK);
            float clearDepth = glGetFloat(GL_DEPTH_CLEAR_VALUE);
            glGetFloatv(GL_COLOR_CLEAR_VALUE, savedClear);
            glGetBooleanv(GL_COLOR_WRITEMASK, savedMask);
            if (scissor) glDisable(GL_SCISSOR_TEST);
            glDepthMask(true);
            glColorMask(true, true, true, true);
            glClearColor(0, 0, 0, 0);
            glClearDepth(1);
            glClear(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT);
            glClearColor(savedClear.get(0), savedClear.get(1), savedClear.get(2), savedClear.get(3));
            glClearDepth(clearDepth);
            giveBackColorMask();
            glDepthMask(depthMask);
            if (scissor) glEnable(GL_SCISSOR_TEST);
            began = true;
        } catch (Throwable t) {
            fail(t);
            giveBackFramebuffer();
        }
    }

    // ---- the photos on the wall of the missing (the author, 2026-11-01): each a dead hero's
    // portrait, taken once into a picture of its own (KnoxBarLua.knoxBarPhotoTake), then drawn with
    // the room, in its light.

    public static final int PHOTOS = 11, PHOTO_SIZE = 256;
    // (the empty frame's colour on the sheet's picture, as the bytes it is stored in)
    private static final float[] PHOTO_BACK = {52 / 255f, 46 / 255f, 42 / 255f};
    private final Part[] photoQuad = new Part[PHOTOS];
    private final int[] photoTex = new int[PHOTOS], photoDepth = new int[PHOTOS], photoFbo = new int[PHOTOS];
    private final boolean[] photoKept = new boolean[PHOTOS];
    private final int[] photoView = new int[4];
    private final java.nio.ByteBuffer photoMask = BufferUtils.createByteBuffer(16);
    private final FloatBuffer photoClear = BufferUtils.createFloatBuffer(16);
    private int photoDraw, photoRead;
    private boolean photoScissor, photoSrgb, photoDepthMask, photoOpen;
    private boolean photoFailed;   // the video card wouldn't make one: no more tries, the sheets keep their drawn ones

    // (strips across the photo, as the sheet's own: it bends with it)
    private static final int PHOTO_STRIPS = 6;

    /**
     * A photo's place on its sheet (the slot-th pinned one), metres in the sheet's own frame: how far
     * down from its pin the middle is, how far right of the sheet's middle; its size; the shade (main
     * thread, before load's frame). It rides the sheet in the wind (the author, 2026-11-02).
     */
    public void photoPlace(int slot, float down, float across, float w, float h, float shade) {
        if (slot < 0 || slot >= PHOTOS) return;
        Part p = new Part();
        p.grow((PHOTO_STRIPS + 1) * 2 * STRIDE);
        p.growIndex(PHOTO_STRIPS * 6);
        // (MenuGen's barLooseSheet: x runs down from the pin, face up y; the picture's left at +z.
        // u along the sheet; v from the picture's bottom, as a target's is)
        for (int i = 0; i <= PHOTO_STRIPS; i++) {
            float x = (down - h / 2 + h * i / PHOTO_STRIPS) * U, v = 1f - (float) i / PHOTO_STRIPS;
            for (int side = 0; side < 2; side++) {
                p.data[p.size++] = x;
                p.data[p.size++] = 0.0034f * U;
                p.data[p.size++] = (-across + (side == 0 ? w / 2 : -w / 2)) * U;
                p.data[p.size++] = 0;
                p.data[p.size++] = 1;
                p.data[p.size++] = 0;
                p.data[p.size++] = side;
                p.data[p.size++] = v;
                p.data[p.size++] = shade;
                p.data[p.size++] = shade;
                p.data[p.size++] = shade;
                p.data[p.size++] = 0;
            }
        }
        for (int i = 0; i < PHOTO_STRIPS; i++) {
            int a = i * 2;
            int[] order = {a, a + 1, a + 3, a, a + 3, a + 2};
            for (int k : order) p.indices[p.indexCount++] = k;
        }
        photoQuad[slot] = p;
    }

    public int photoTarget(int slot) {
        return photoFbo[slot];
    }

    /** Render thread: what follows lands in the photo's picture. False: it can't, nothing changed. */
    public boolean photoBegin(int slot) {
        if (failure != null || released || began || !glReady || photoOpen || photoFailed || slot < 0 || slot >= PHOTOS) return false;
        try {
            photoDraw = glGetInteger(GL_DRAW_FRAMEBUFFER_BINDING);
            photoRead = glGetInteger(GL_READ_FRAMEBUFFER_BINDING);
            glGetIntegerv(GL_VIEWPORT, photoView);
            photoScissor = glIsEnabled(GL_SCISSOR_TEST);
            photoSrgb = glIsEnabled(GL_FRAMEBUFFER_SRGB);
            photoDepthMask = glGetBoolean(GL_DEPTH_WRITEMASK);
            glGetBooleanv(GL_COLOR_WRITEMASK, photoMask);
            glGetFloatv(GL_COLOR_CLEAR_VALUE, photoClear);
            if (photoFbo[slot] == 0) {
                // (the texture bound here is put back: the game's own is bound on this unit - overhaul, 2026-11-04)
                int was = glGetInteger(GL_TEXTURE_BINDING_2D);
                photoTex[slot] = glGenTextures();
                glBindTexture(GL_TEXTURE_2D, photoTex[slot]);
                glTexImage2D(GL_TEXTURE_2D, 0, GL_SRGB8_ALPHA8, PHOTO_SIZE, PHOTO_SIZE, 0, GL_RGBA, GL_UNSIGNED_BYTE, (java.nio.ByteBuffer) null);
                glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR_MIPMAP_LINEAR);
                glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
                glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
                glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
                glGenerateMipmap(GL_TEXTURE_2D);
                glBindTexture(GL_TEXTURE_2D, was);
                photoDepth[slot] = glGenRenderbuffers();
                glBindRenderbuffer(GL_RENDERBUFFER, photoDepth[slot]);
                glRenderbufferStorage(GL_RENDERBUFFER, GL_DEPTH_COMPONENT24, PHOTO_SIZE, PHOTO_SIZE);
                glBindRenderbuffer(GL_RENDERBUFFER, 0);
                photoFbo[slot] = glGenFramebuffers();
                glBindFramebuffer(GL_FRAMEBUFFER, photoFbo[slot]);
                glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, photoTex[slot], 0);
                glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_RENDERBUFFER, photoDepth[slot]);
                try {
                    check("photo");
                } catch (IllegalStateException e) {
                    // (not kept half made: the next try drew into it - overhaul, 2026-11-04)
                    photoFailed = true;
                    freePhoto(slot);
                    throw e;
                }
            }
            glBindFramebuffer(GL_FRAMEBUFFER, photoFbo[slot]);
            glViewport(0, 0, PHOTO_SIZE, PHOTO_SIZE);
            // (the game's colours as they are: the room reads the picture as sRGB)
            glDisable(GL_FRAMEBUFFER_SRGB);
            glDisable(GL_SCISSOR_TEST);
            glDepthMask(true);
            glColorMask(true, true, true, true);
            glClearColor(PHOTO_BACK[0], PHOTO_BACK[1], PHOTO_BACK[2], 1f);
            glClear(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT);
            photoOpen = true;
            return true;
        } catch (Throwable t) {
            // (a photo isn't worth the frame: the sheet keeps its drawn one)
            System.out.println("[Knox] the bar's photo: " + t);
            photoGiveBack();
            return false;
        }
    }

    /** Render thread: the take is over; kept, it goes on the wall. */
    public void photoEnd(int slot, boolean keep) {
        if (!photoOpen) return;
        photoOpen = false;
        if (keep) {
            // (the room's shader throws away what its alpha says isn't there: all of it is)
            glColorMask(false, false, false, true);
            glClearColor(0f, 0f, 0f, 1f);
            glDisable(GL_SCISSOR_TEST);
            glClear(GL_COLOR_BUFFER_BIT);
            int was = glGetInteger(GL_TEXTURE_BINDING_2D);
            glBindTexture(GL_TEXTURE_2D, photoTex[slot]);
            glGenerateMipmap(GL_TEXTURE_2D);
            glBindTexture(GL_TEXTURE_2D, was);
            photoKept[slot] = true;
        }
        photoGiveBack();
    }

    private void photoGiveBack() {
        glBindFramebuffer(GL_DRAW_FRAMEBUFFER, photoDraw);
        glBindFramebuffer(GL_READ_FRAMEBUFFER, photoRead);
        glViewport(photoView[0], photoView[1], photoView[2], photoView[3]);
        glClearColor(photoClear.get(0), photoClear.get(1), photoClear.get(2), photoClear.get(3));
        glColorMask(photoMask.get(0) != 0, photoMask.get(1) != 0, photoMask.get(2) != 0, photoMask.get(3) != 0);
        glDepthMask(photoDepthMask);
        set(GL_SCISSOR_TEST, photoScissor);
        set(GL_FRAMEBUFFER_SRGB, photoSrgb);
    }

    /** The photos kept so far, on their sheets. The room's program is in use. */
    private void drawPhotos(Program p) {
        // (a hair over the sheet: at this distance the depth can't tell them apart otherwise. Given back
        // as it was: the game never sets it, Viewpoint may - overhaul, 2026-11-04)
        boolean any = false;
        for (int i = 0; i < PHOTOS && !any; i++) any = photoKept[i];
        if (!any) return;
        glUseProgram(p.id);
        glDepthFunc(GL_LEQUAL);
        glDepthMask(true);
        glUniform1f(p.u("uEmit"),0);
        boolean offsetWas = glIsEnabled(GL_POLYGON_OFFSET_FILL);
        float factorWas = glGetFloat(GL_POLYGON_OFFSET_FACTOR), unitsWas = glGetFloat(GL_POLYGON_OFFSET_UNITS);
        glEnable(GL_POLYGON_OFFSET_FILL);
        glPolygonOffset(-1f, -1f);
        int slot = 0;
        for (int i = 0; i < moving.size() && slot < PHOTOS; i++) {
            Part sheet = moving.get(i);
            if (sheet.moves != PINNED) continue;
            Part q = photoQuad[slot];
            if (photoKept[slot] && q != null) {
                if (q.vao == 0) buildPart(q);
                uniform(p.u("uModel"), sheet.now);
                uniform3(p.u("uNormalMat"), sheet.normalNow);
                glUniform3f(p.u("uFlutter"), sheet.lift, sheet.phase, sheet.length);
                bindTexture(12, photoTex[slot]);
                glBindVertexArray(q.vao);
                glDrawElements(GL_TRIANGLES, q.indexCount, GL_UNSIGNED_INT, 0);
            }
            slot++;
        }
        glUniform3f(p.u("uFlutter"), 0f, 0f, 0f);
        glPolygonOffset(factorWas, unitsWas);
        set(GL_POLYGON_OFFSET_FILL, offsetWas);
    }

    private void freePhoto(int i) {
        if (photoFbo[i] != 0) glDeleteFramebuffers(photoFbo[i]);
        if (photoDepth[i] != 0) glDeleteRenderbuffers(photoDepth[i]);
        if (photoTex[i] != 0) glDeleteTextures(photoTex[i]);
        photoFbo[i] = photoDepth[i] = photoTex[i] = 0;
        photoKept[i] = false;
    }

    // 21 Dec, author. An in-place graphics rebuild does not repeat the Lua
    // portrait queue. Move its render targets on the GL thread before release.
    void movePhotosTo(KnoxBarFrame next) {
        for(int i=0;i<PHOTOS;i++){
            Part q=photoQuad[i];
            if(q==null||next.photoQuad[i]!=null)continue;
            if(q.vao!=0){
                allBuffers.remove(Integer.valueOf(q.vbo));
                allBuffers.remove(Integer.valueOf(q.ibo));
                next.allBuffers.add(q.vbo);
                next.allBuffers.add(q.ibo);
            }
            next.photoQuad[i]=q;
            photoQuad[i]=null;
            next.photoTex[i]=photoTex[i];
            next.photoDepth[i]=photoDepth[i];
            next.photoFbo[i]=photoFbo[i];
            next.photoKept[i]=photoKept[i];
            photoTex[i]=photoDepth[i]=photoFbo[i]=0;
            photoKept[i]=false;
        }
    }

    private void freePhotos() {
        if(paperTube!=null){paperTube.close();paperTube=null;}
        for (int i = 0; i < PHOTOS; i++) {
            freePhoto(i);
            if (photoQuad[i] != null && photoQuad[i].vao != 0) glDeleteVertexArrays(photoQuad[i].vao);
            photoQuad[i] = null;
        }
        photoFailed = false;
    }

    /** Begun and still open: the heroes the game draws go into target(). */
    public boolean begun() {
        return began;
    }

    public int target() {
        return hdrFbo;
    }

    void shelter(float[] bags) {
        if (winter()) snowVI.map.actors(heroCaps, heroCount, bags);
    }

    /**
     * The heroes' capsules, world scene units, {@link #CAPSULE} floats each: CAPSULES at most a
     * hero, `count` of them for each (0: no hero there). Copied.
     */
    public void heroes(float[] capsules, int[] count) {
        System.arraycopy(capsules, 0, heroCaps, 0, heroCaps.length);
        System.arraycopy(count, 0, heroCount, 0, HEROES);
    }

    /** The cigarette's ember, world scene units; glow 0..1 (a drag), below 0: none; shown 0..1: its smoker out of the dark. */
    public void ember(float x, float y, float z, float glow, float shown) {
        emberX = x;
        emberY = y;
        emberZ = z;
        emberGlow = glow;
        emberShown = shown;
    }

    /**
     * Where each hero breathes from: HEROES of x y z, then which way (world scene units; none: 0 0 0).
     * Copied.
     */
    public void mouths(float[] sixEach) {
        System.arraycopy(sixEach, 0, mouths, 0, mouths.length);
    }

    /** How many times the door has slammed so far, and how hard the last time, 0..1 (for its sound). */
    public int doorBangs() {
        return life.bangs();
    }

    public float doorBangPower() {
        return life.bangPower();
    }

    /** The gust now, 0..1 (for the sound, on the main thread). */
    public float gustNow() {
        return winter()?windVI.source:gustAt(lastTime);
    }

    /** How far the door lets the storm in now, 0..1 (for the sound, on the main thread). */
    public float doorLetsIn() {
        float time = lastTime;
        return life.doorLetsIn(time, winter()?windVI.source:gustAt(time));
    }

    /** tools\barframe: the heroes' stand-ins drawn too, as grey figures in the room's light. */
    public void showStandIns(boolean shown) {
        standInsShown = shown;
        standInWalkers = shown;
    }

    // The first frames of anything new on the card are watched: each pass asks it whether it took that
    // pass, and the last frame looks at the picture itself. A card that compiles every shader and then
    // draws nothing gave a black menu with no word said (QA, 2026-11-04: none of the GLSL has been on
    // AMD, Intel or Mesa). What's wrong goes through fail(), and Lua takes the player to the camp. Only
    // the first frames: asking the card makes the driver wait.
    private static final int WATCH_FRAMES = 8;
    // (linear, before the glow; the room at its darkest stands far above it: tools/barframe, both
    // qualities, 2026-11-04)
    private static final float ALIVE = 0.02f;
    private int watchFrames, watchFbo;
    private boolean dofWatched;
    private FloatBuffer watchRow;

    private static void forgetCardErrors() {
        // (bounded: a lost context can answer for ever)
        for (int i = 0; i < 16 && glGetError() != GL_NO_ERROR; i++) { }
    }

    private static void cardOk(String what) {
        int e = glGetError();
        if (e != GL_NO_ERROR) throw new IllegalStateException("the video card refused " + what + ": 0x" + Integer.toHexString(e));
    }

    /** The last watched frame: a look along three rows of what goes to the screen. */
    private void lookAtPicture() {
        glBindFramebuffer(GL_READ_FRAMEBUFFER, watchFbo);
        int need = width * 4;
        if (watchRow == null || watchRow.capacity() < need) watchRow = BufferUtils.createFloatBuffer(need);
        boolean alive = false;
        KnoxPixels pack = KnoxPixels.pack();
        try {
            for (int r = 1; r <= 3 && !alive; r++) {
                watchRow.clear();
                glReadPixels(0, height * r / 4, width, 1, GL_RGBA, GL_FLOAT, watchRow);
                for (int x = 0; x < width && !alive; x += 4) {
                    alive = watchRow.get(x * 4) + watchRow.get(x * 4 + 1) + watchRow.get(x * 4 + 2) > ALIVE;
                }
            }
        } finally {
            pack.close();
        }
        cardOk("the look at the picture");
        if (!alive) throw new IllegalStateException("the picture stayed black");
    }

    /** The room around the heroes, the air, the picture: onto whatever was the target at begin(). */
    public void end(float time) {
        if (!began) return;
        began = false;
        // everything we're about to touch, to hand it back as it was
        int program = glGetInteger(GL_CURRENT_PROGRAM);
        int vao = glGetInteger(GL_VERTEX_ARRAY_BINDING);
        int arrayBuffer = glGetInteger(GL_ARRAY_BUFFER_BINDING);
        int active = glGetInteger(GL_ACTIVE_TEXTURE);
        boolean blend = glIsEnabled(GL_BLEND), depth = glIsEnabled(GL_DEPTH_TEST), cull = glIsEnabled(GL_CULL_FACE);
        boolean scissor = glIsEnabled(GL_SCISSOR_TEST), stencil = glIsEnabled(GL_STENCIL_TEST);
        boolean alpha = glIsEnabled(GL11.GL_ALPHA_TEST), multi = glIsEnabled(GL_MULTISAMPLE);
        boolean pointSize = glIsEnabled(GL_PROGRAM_POINT_SIZE), srgb = glIsEnabled(GL_FRAMEBUFFER_SRGB);
        boolean depthMask = glGetBoolean(GL_DEPTH_WRITEMASK);
        int depthFunc = glGetInteger(GL_DEPTH_FUNC);
        int srcRgb = glGetInteger(GL_BLEND_SRC_RGB), dstRgb = glGetInteger(GL_BLEND_DST_RGB);
        int srcA = glGetInteger(GL_BLEND_SRC_ALPHA), dstA = glGetInteger(GL_BLEND_DST_ALPHA);
        int blendEq = glGetInteger(GL_BLEND_EQUATION_RGB);
        glGetBooleanv(GL_COLOR_WRITEMASK, savedMask);
        try {
            // (what the game's own drawing left behind isn't ours to answer for)
            if (watchFrames > 0) forgetCardErrors();
            glDisable(GL_BLEND);
            glDisable(GL_CULL_FACE);
            glDisable(GL_SCISSOR_TEST);
            glDisable(GL_STENCIL_TEST);
            glDisable(GL11.GL_ALPHA_TEST);
            glDisable(GL_FRAMEBUFFER_SRGB);
            glEnable(GL_MULTISAMPLE);
            glEnable(GL_PROGRAM_POINT_SIZE);
            glColorMask(true, true, true, true);
            glBlendEquation(GL_FUNC_ADD);
            render(time);
            if (watchFrames > 0) {
                cardOk("the frame");
                if (--watchFrames == 0) lookAtPicture();
            }
        } catch (Throwable t) {
            fail(t);
        }
        // back as it was
        if((lighting&THIRD)!=0) {
            glBindSampler(14,0);
            bindTexture(0,0);bindTexture(1,0);bindTexture(14,0);
            glActiveTexture(GL_TEXTURE0+13);glBindTexture(GL_TEXTURE_BUFFER,0);
        }
        for (int unit = 8; unit <= 13; unit++) {
            glActiveTexture(GL_TEXTURE0 + unit);
            glBindTexture(GL_TEXTURE_2D, 0);
            glBindTexture(GL_TEXTURE_2D_MULTISAMPLE, 0);
        }
        glActiveTexture(active);
        glUseProgram(program);
        glBindVertexArray(vao);
        glBindBuffer(GL_ARRAY_BUFFER, arrayBuffer);
        set(GL_BLEND, blend);
        set(GL_DEPTH_TEST, depth);
        set(GL_CULL_FACE, cull);
        set(GL_SCISSOR_TEST, scissor);
        set(GL_STENCIL_TEST, stencil);
        set(GL11.GL_ALPHA_TEST, alpha);
        set(GL_MULTISAMPLE, multi);
        set(GL_PROGRAM_POINT_SIZE, pointSize);
        set(GL_FRAMEBUFFER_SRGB, srgb);
        glDepthMask(depthMask);
        glDepthFunc(depthFunc);
        glDepthRange(0, 1);
        glBlendFuncSeparate(srcRgb, dstRgb, srcA, dstA);
        glBlendEquation(blendEq);
        giveBackColorMask();
        giveBackFramebuffer();
    }

    /** The menu is loading a save: the frame's targets off the video card till it's back (begin() builds them anew). */
    public void rest() {
        // (queued only when no frame was begun: still begun means its end() was lost - QA, 2026-10-31)
        if (began) {
            began = false;
            giveBackColorMask();
            giveBackFramebuffer();
        }
        freeTargets();
    }

    private void giveBackColorMask() {
        glColorMask(savedMask.get(0) != 0, savedMask.get(1) != 0, savedMask.get(2) != 0, savedMask.get(3) != 0);
    }

    private void giveBackFramebuffer() {
        glBindFramebuffer(GL_DRAW_FRAMEBUFFER, savedDraw);
        glBindFramebuffer(GL_READ_FRAMEBUFFER, savedRead);
        glViewport(savedViewport[0], savedViewport[1], savedViewport[2], savedViewport[3]);
    }

    private static void set(int what, boolean on) {
        if (on) glEnable(what);
        else glDisable(what);
    }

    void fail(Throwable t) {
        failure = String.valueOf(t);
        began = false;
        System.out.println("KnoxBarFrame: " + failure);
        t.printStackTrace(System.out);
    }

    static float gustAt(float t) {
        float s = (float) (Math.sin(t * 0.31) + 0.6 * Math.sin(t * 0.73 + 1.3) + 0.35 * Math.sin(t * 1.7 + 0.4));
        float g = Math.max(0f, Math.min(1f, (s - 0.2f) / 1.3f));
        return g * g * (3f - 2f * g);
    }

    // (volatile: the sound asks on the main thread)
    private volatile float lastTime;

    // Author, 16 Dec 2026. Project once per real frame, before UI3DScene begins.
    // The test viewer enters directly through render() with no character pass.
    private boolean cameraPrepared;
    void prepareCamera(float time) {
        float[] c = camera;
        eye.set(c[1], c[2], c[3]);
        target.set(c[4], c[5], c[6]);
        // (the head's roll on the walk about the bar: KnoxBarWalkLua)
        if (c.length > 9) up.set(c[7], c[8], c[9]);
        proj.setPerspective((float) Math.toRadians(c[0]), width / (float) height, NEAR, FAR);
        view.setLookAt(eye, target, up);
        textureDetail();
        clockCutV();
        if(neural!=null)neural.project(proj,view,eye,NEAR,FAR,lighting,time);
        proj.mul(view, viewProj);
        viewProj.invert(invViewProj);
        proj.invert(invProj);
        cameraPrepared = true;
    }

    void actorCamera(Matrix4f projection) {
        if (began && cameraPrepared) {
            glViewport(0, 0, width, height);
            projection.set(proj);
        }
    }

    KnoxBarFrame replace(boolean previous) {
        KnoxBarFrame next = new KnoxBarFrame(source, previous);
        next.props.addAll(props);
        next.standInWalkers = standInWalkers;
        next.needleTarget = needleTarget;
        next.wickLow = wickLow;
        return next;
    }

    void abandon() {
        cameraPrepared = false;
        if (began) {
            began = false;
            giveBackColorMask();
            giveBackFramebuffer();
        }
    }

    private void render(float time) {
        lastTime = time;
        prepareTargetsT();
        if(COUNTS_T)countFrameT++;
        // (not "high": the main thread may have changed it since begin(), and the targets are begin()'s)
        boolean best = builtQuality == 1;
        if (!cameraPrepared) prepareCamera(time);
        cameraPrepared = false;
        float gust = gustAt(time)*(cycle()?(.19f+.97f*dayV.snow()*.01f):1f);
        queryCount = 0;

        // (animations off: the time stands, and all with it. A long frame doesn't fling anything)
        float dt = stepTime < 0 ? 0f : Math.max(0f, Math.min(0.1f, time - stepTime));
        stepTime = time;
        life=winter()?stormLifeVI:baseLife;
        if(!classic&&!winter()){debrisVI.part.hidden=true;looseVI.dirty=true;}
        if(winter()){airVI(dt);gust=windVI.source;}
        windIn += dt * (1f + 1.5f * gust);
        windOut += dt * (0.6f + 1.6f * gust);
        emberNow[0] = emberX;
        emberNow[1] = emberY;
        emberNow[2] = emberZ;
        emberNow[3] = emberShown > 0 ? emberGlow : -1;
        life.step(dt, time, emberNow, mouths);

        if(CPU_T)tickT(0);
        cycleBegin(time,dt,gust);
        if(winter()){
            snowVI.tuned=tune(WEATHER);
            snowVI.map.sight(viewProj,eye);
            snowVI.step(windVI,life.doorLetsIn(time,gust),dt,dayV.day);
            chill(dt,elapsedVI<.001f);
            moveLitterVI(dt,life.doorLetsIn(time,gust));
        }
        if(CPU_T)tickT(1);
        moveThings(time, gust);
        updatePlushSnow(dt);
        if (!classic) {
            selectStage(lighting);
            selectStorm();
            selectRays();
            selectIV(time,dt,gust);
            planVI(time,dt,gust);
            visibilityT();
            if(tune(SUBMISSION))frameSubmissionT();
            if(!builtMS)pTone=pTone==toneIV?oneToneIV:pTone==toneIII?oneToneIII:oneTone;
        }
        mark("start");

        if(CPU_T)tickT(2);
        updateShadow();
        mark("shadow");
        if(CPU_T)tickT(3);
        stageShadows(time);
        if(CPU_T)tickT(4);
        mark("bulbs-shadow");
        if(activeIV()) passesIV(time,gust);
        else if((lighting&THIRD)!=0) rayPasses(time,gust);
        if(profile)mark("rays");
        if((lighting&MIRROR)!=0) drawCounterImage(time,gust);
        if(CPU_T)tickT(5);
        mark("local");
        beginVariantsT();
        if(winter()){relightVI();mark("relight");}
        if (neural != null) WinterPresent.checkpoint(neural, 1);

        // the room over what the heroes left
        glBindFramebuffer(GL_FRAMEBUFFER, hdrFbo);
        glViewport(0, 0, width, height);
        glEnable(GL_DEPTH_TEST);
        glDepthFunc(GL_LEQUAL);
        glDepthMask(true);
        prepass();
        if(profile)mark("zroom");
        fillLampsT(time,gust);
        if(earlyT&&!coveredT)surfacesT=false;
        if(surfacesT)bindSurfacesT(time,gust,best);
        bindRoomT(time,gust,best);
        // 21 Dec, author. Let the raised arms occlude the expensive room fragments.
        drawWrist();
        drawParts(pRoom, false);
        if(profile)mark("cord");
        drawPhotos(pRoom);
        if (standInsShown) {
            bindTexture(12, white1);
            Program bodyT=pRoom;
            if(surfacesT&&earlyT){
                bodyT=bySurfaceT[PLAIN_T]!=null?bySurfaceT[PLAIN_T]:bySurfaceT[MIXED_T];
                glUseProgram(bodyT.id);glDepthMask(false);
                glUniform1i(bodyT.u("uCanSettle6"),0);
                glUniform1i(bodyT.u("useTable6"),0);
            }
            for (int h = 0; h < HEROES; h++) drawCapsules(bodyT, heroCaps, h * CAPSULES * CAPSULE, heroCount[h], null, true);
            if(bodyT!=pRoom){glUseProgram(pRoom.id);glDepthMask(true);}
        }
        if(CPU_T)tickT(6);
        endVariantsT();
        mark("room");
        if (neural != null) WinterPresent.checkpoint(neural, 2);
        if((lighting&PILE)!=0) drawNap();

        // the whiteout, where nothing stands (from the far end of depth: alpha 0 too)
        glDepthMask(false);
        glDepthRange(1, 1);
        glUseProgram(pSky.id);
        if(pSky==skyII||pSky==skyIV) stormTime(pSky,time,gust);
        uniform(pSky.u("uInvViewProj"), invViewProj);
        glUniform3f(pSky.u("uEye"), eye.x, eye.y, eye.z);
        glUniform1f(pSky.u("uTime"), time);
        glUniform1f(pSky.u("uGust"), gust);
        glBindVertexArray(noMeshVao);
        glDrawArrays(GL_TRIANGLES, 0, 3);
        glDepthRange(0, 1);
        mark("sky");

        // the dead out in the whiteout: shapes in the snow over the sky (its alpha 0 stays: no fog
        // of the room on them, nor a depth of theirs)
        glEnable(GL_BLEND);
        glBlendFuncSeparate(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA, GL_ZERO, GL_ONE);
        glUseProgram(pWalker.id);
        uniform(pWalker.u("uViewProj"), viewProj);
        glUniform3f(pWalker.u("uColor"), WALKER_COLOR[0], WALKER_COLOR[1], WALKER_COLOR[2]);
        glUniform1f(pWalker.u("uGust"), gust);
        drawWalkers(pWalker, true);
        glDisable(GL_BLEND);
        mark("walkers");

        // the snow driven past the openings: over the sky and the dead, behind the room
        glEnable(GL_BLEND);
        glBlendFuncSeparate(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA, GL_ZERO, GL_ONE);
        glUseProgram(pSnow.id);
        uniform(pSnow.u("uViewProj"), viewProj);
        glUniform1f(pSnow.u("uWind"), windOut);
        glUniform1f(pSnow.u("uWindNow"), classic ? .27f + .70f * gust : .6f + 1.6f * gust);
        glUniform1f(pSnow.u("uPixel"), classic ? Math.max(1.15f, height / 1080f) : height / 1080f);
        glUniform2f(pSnow.u("uScreen"), width, height);
        glUniform1f(pSnow.u("uAlpha"), classic ? .49f : cycle() ? Math.min(.93f, dayV.weather * 1.35f) : .8f);
        glUniform1f(pSnow.u("uProjY"), proj.m11());
        glUniform3f(pSnow.u("uColor"), SNOW_COLOR[0], SNOW_COLOR[1], SNOW_COLOR[2]);
        glUniform3f(pSnow.u("uPale"), SNOW_PALE[0], SNOW_PALE[1], SNOW_PALE[2]);
        glBindVertexArray(noMeshVao);
        glDrawArraysInstanced(GL_TRIANGLE_STRIP, 0, 4, SNOW);
        glDisable(GL_BLEND);
        mark("snow");

        // the panes, over the whiteout
        glEnable(GL_BLEND);
        glBlendFuncSeparate(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA, GL_ZERO, GL_ONE);
        useRoom(pGlass);
        if ((lighting & FINISH) != 0) stageRoom(pGlass);
        if(winter())glUniform1f(pGlass.u("uHoar6"),frostVI);
        drawParts(pGlass, true);
        if (lighting != 0) glBindSampler(7,0);
        if((lighting&THIRD)!=0)glBindSampler(14,0);
        if(activeIV())bindTexture(15,0);
        glDisable(GL_BLEND);
        glDisable(GL_DEPTH_TEST);
        mark("glass");

        // one depth without the samples: the AO, the air, the motes read it
        glBindFramebuffer(GL_READ_FRAMEBUFFER, hdrFbo);
        if(!sharedT){
            glBindFramebuffer(GL_DRAW_FRAMEBUFFER, depthFbo);
            glBlitFramebuffer(0, 0, width, height, 0, 0, width, height, GL_DEPTH_BUFFER_BIT, GL_NEAREST);
        }
        mark("depth");
        if(activeIV()) gatherIV(time,gust);

        int halfW = Math.max(1, width / 2), halfH = Math.max(1, height / 2);
        int ao = white1, air = black1;
        if (best) {
            glBindFramebuffer(GL_FRAMEBUFFER, aoFbo);
            glViewport(0, 0, halfW, halfH);
            glUseProgram(pAo.id);
            bindTexture(8, depthTex);
            glUniform1i(pAo.u("uDepth"), 8);
            uniform(pAo.u("uProj"), proj);
            uniform(pAo.u("uInvProj"), invProj);
            glUniform2f(pAo.u("uTexel"), 1f / halfW, 1f / halfH);
            glBindVertexArray(noMeshVao);
            glDrawArrays(GL_TRIANGLES, 0, 3);
            blur(aoTex, aoFbo2, 1f / halfW, 0f);
            blur(aoTex2, aoFbo, 0f, 1f / halfH);
            ao = aoTex;
            mark("ao");

            if(ecoShafts&&economise()&&width>=900){
                halfW=Math.max(432,width/3);
                halfH=Math.max(1,Math.round(halfW*(height/(float)width)));
            }
            fitHazeVI(halfW,halfH);
            glBindFramebuffer(GL_FRAMEBUFFER, airFbo);
            glViewport(0, 0, halfW, halfH);
            boolean mistTuned=mistT!=null&&tune(WEATHER)&&pAir==airIV;
            if(mistTuned)exchangeT(airIV,mistT);
            glUseProgram(pAir.id);
            bindTexture(8, depthTex);
            bindTexture(9, shadowNow);
            glUniform1i(pAir.u("uDepth"), 8);
            glUniform1i(pAir.u("uShadow"), 9);
            uniform(pAir.u("uInvViewProj"), invViewProj);
            uniform(pAir.u("uLightViewProj"), lightMatrix);
            glUniform3f(pAir.u("uEye"), eye.x, eye.y, eye.z);
            sunDirectionV(pAir);
            glUniform2f(pAir.u("uSplit"), SPLIT_A, SPLIT_B);
            glUniform3f(pAir.u("uAirPower"), AIR_POWER[0], AIR_POWER[1], AIR_POWER[2]);
            glUniform1f(pAir.u("uWallZ"), WALL_Z);
            glUniform1f(pAir.u("uTime"), time);
            glUniform1f(pAir.u("uGust"), gust);
            glUniform3f(pAir.u("uAirColor"), AIR_COLOR[0], AIR_COLOR[1], AIR_COLOR[2]);
            glUniform1i(pAir.u("uSteps"), 32);
            if ((lighting & AIR) != 0) stageLights(pAir);
            if(pAir==airII||pAir==airIII||pAir==airIV) stormTime(pAir,time,gust);
            if(pAir==airIII||pAir==airIV) mistInputs();
            if(winter())setFlurryVI();
            if(pAir==airIV&&cycle()){
                feed(pAir,7,shadowNow,"uShaftDepth");
                glBindSampler(7,pointComparison);
            }
            glBindVertexArray(noMeshVao);
            glDrawArrays(GL_TRIANGLES, 0, 3);
            if(pAir==airIV&&cycle())glBindSampler(7,0);
            if(mistTuned)exchangeT(airIV,mistT);
            blur(airTex, airFbo2, 1f / halfW, 0f);
            blur(airTex2, airFbo, 0f, 1f / halfH);
            air = airTex;
            mark("air");
        }

        // light into the picture, sample by sample
        glBindFramebuffer(GL_FRAMEBUFFER, sharedT?toneTargetT:pictureFbo);
        glViewport(0, 0, width, height);
        glUseProgram(pTone.id);
        if(pTone==toneIV||pTone==oneToneIV) resolveIV();
        bindMultisample(8, hdrColor);
        bindMultisample(9, hdrDepth);
        bindTexture(10, ao);
        bindTexture(11, air);
        glUniform1i(pTone.u("uHdr"), 8);
        glUniform1i(pTone.u("uDepth"), 9);
        glUniform1i(pTone.u("uAo"), 10);
        glUniform1i(pTone.u("uAir"), 11);
        glUniform1i(pTone.u("uSamples"), samples);
        glUniform1f(pTone.u("uNear"), NEAR);
        glUniform1f(pTone.u("uFar"), FAR);
        uniform(pTone.u("uInvViewProj"), invViewProj);
        glUniform3f(pTone.u("uHomeEye"), HOME_EYE.x, HOME_EYE.y, HOME_EYE.z);
        glUniform3f(pTone.u("uHomeDir"), HOME_DIR.x, HOME_DIR.y, HOME_DIR.z);
        glBindVertexArray(noMeshVao);
        glDrawArrays(GL_TRIANGLES, 0, 3);
        unbindMultisample(8);
        unbindMultisample(9);
        if(sharedT)glBindFramebuffer(GL_FRAMEBUFFER,pictureFbo);
        mark("tone");

        // the motes: to the picture, behind what stands in front of them
        if (best) {
            glEnable(GL_DEPTH_TEST);
            glDepthFunc(GL_LEQUAL);
            glDepthMask(false);
            glEnable(GL_BLEND);
            glBlendFunc(GL_ONE, GL_ONE);
            glUseProgram(pMotes.id);
            uniform(pMotes.u("uViewProj"), viewProj);
            uniform(pMotes.u("uLightViewProj"), lightMatrix);
            bindTexture(9, shadowNow);
            glUniform1i(pMotes.u("uShadow"), 9);
            glUniform3f(pMotes.u("uBoxMin"), -2.4f * U, 0.02f * U, -8f * U);
            glUniform3f(pMotes.u("uBoxSize"), 8.5f * U, 2.6f * U, 6.5f * U);
            glUniform1f(pMotes.u("uTime"), time);
            glUniform1f(pMotes.u("uWind"), windIn);
            glUniform1f(pMotes.u("uGust"), gust);
            if ((lighting & AIR) != 0) stageLights(pMotes);
            if(pMotes==motesII||pMotes==motesIV) stormTime(pMotes,time,gust);
            glUniform1f(pMotes.u("uPixel"), height / 1080f);
            glUniform3f(pMotes.u("uColor"), MOTE_COLOR[0], MOTE_COLOR[1], MOTE_COLOR[2]);
            glBindVertexArray(noMeshVao);
            glEnable(POINT_SPRITE);   // (the game's context is the compatibility one: no gl_PointCoord without)
            glDrawArrays(GL_POINTS, 0, MOTES);
            glDisable(POINT_SPRITE);
            glDisable(GL_BLEND);
            glDisable(GL_DEPTH_TEST);
            mark("motes");
        }

        // what drifts in the room: light the air scatters, behind what stands before it
        if (life.shown() > 0) {
            glEnable(GL_DEPTH_TEST);
            glDepthFunc(GL_LEQUAL);
            glDepthMask(false);
            glEnable(GL_BLEND);
            glBlendFuncSeparate(GL_ONE, GL_ONE, GL_ZERO, GL_ONE);
            glUseProgram(pPuff.id);
            if(pPuff==puffII||pPuff==puffIII||pPuff==puffIV) stormTime(pPuff,time,gust);
            uniform(pPuff.u("uViewProj"), viewProj);
            uniform(pPuff.u("uLightViewProj"), lightMatrix);
            bindTexture(9, shadowNow);
            glUniform1i(pPuff.u("uShadow"), 9);
            glUniform3f(pPuff.u("uRight"), view.m00(), view.m10(), view.m20());
            glUniform3f(pPuff.u("uUp"), view.m01(), view.m11(), view.m21());
            glUniform2f(pPuff.u("uScreen"), width, height);
            glUniform1f(pPuff.u("uPixel"), height / 1080f);
            glUniform1f(pPuff.u("uProjY"), proj.m11());
            glUniform3fv(pPuff.u("uLit"), PUFF_LIT);
            glUniform3fv(pPuff.u("uDark"), PUFF_DARK);
            glUniform4f(pPuff.u("uEmber"), emberX, emberY, emberZ, emberNow[3]);
            glBindVertexArray(puffVao);
            glBindBuffer(GL_ARRAY_BUFFER, puffVbo);
            // (a new store each frame: the card may still be reading the last one)
            glBufferData(GL_ARRAY_BUFFER, KnoxBarLife.MAX * KnoxBarLife.LOOK * 4L, GL_STREAM_DRAW);
            glBufferSubData(GL_ARRAY_BUFFER, 0, life.look);
            glDrawArraysInstanced(GL_TRIANGLE_STRIP, 0, 4, life.shown());
            glDisable(GL_BLEND);
            glDisable(GL_DEPTH_TEST);
            mark("puffs");
        }

        if(winter()){flakesVI(false);mark("weather");}

        // the ember: a spark the bloom makes a glow of, behind what stands before it
        if (emberGlow >= 0) {
            glEnable(GL_DEPTH_TEST);
            glDepthFunc(GL_LEQUAL);
            glDepthMask(false);
            glEnable(GL_BLEND);
            glBlendFunc(GL_ONE, GL_ONE);
            glUseProgram(pEmber.id);
            uniform(pEmber.u("uViewProj"), viewProj);
            glUniform3f(pEmber.u("uPos"), emberX, emberY, emberZ);
            glUniform3f(pEmber.u("uEye"), eye.x, eye.y, eye.z);
            glUniform1f(pEmber.u("uPixel"), height / 1080f);
            glUniform1f(pEmber.u("uGlow"), emberGlow);
            glUniform1f(pEmber.u("uShown"), emberShown*coalNight());
            glUniform1f(pEmber.u("uTime"), time);
            glBindVertexArray(noMeshVao);
            glEnable(POINT_SPRITE);
            glDrawArrays(GL_POINTS, 0, 1);
            glDisable(POINT_SPRITE);
            glDisable(GL_BLEND);
            glDisable(GL_DEPTH_TEST);
            mark("ember");
        }

        if (garlandNow > 0f && !cycle()) {
            glEnable(GL_DEPTH_TEST);
            glDepthFunc(GL_LEQUAL);
            glDepthMask(false);
            glEnable(GL_BLEND);
            glBlendFunc(GL_ONE, GL_ONE);
            glUseProgram(pBulb.id);
            uniform(pBulb.u("uViewProj"), viewProj);
            glUniform3fv(pBulb.u("uBulb"), bulbsNow);
            glUniform3fv(pBulb.u("uBulbCol"), discTintV);
            glUniform1f(pBulb.u("uPixel"), height / 1080f);
            glUniform1f(pBulb.u("uShown"), garlandNow);
            glBindVertexArray(noMeshVao);
            glEnable(POINT_SPRITE);
            glDrawArrays(GL_POINTS, 0, bulbCount);
            glDisable(POINT_SPRITE);
            glDisable(GL_BLEND);
            glDisable(GL_DEPTH_TEST);
            mark("bulbs");
        }

        int shown = depthOfField(dt);
        mark("focus");
        if(neural!=null&&neural.temporal()){
            // DLSS is already temporal. Keep IV's own lighting and exposure history,
            // but never put the older display-space history through DLSS a second time.
            oldFov=proj.m11();previousMode=-1;
        }else shown=calmMotion(shown,dt);
        updateMeter(shown,dt);
        watchFbo = shown == dofTex ? dofFbo : pictureFbo;

        // The reconstructed display image feeds bloom, grading and fine grain.
        shown=reconstruct(shown);
        shown=walkLens(shown,dt);
        int displayW=savedViewport[2],displayH=savedViewport[3];
        // the glow
        glUseProgram(pBloomDown.id);
        if(cycle())bindBrightV();
        glUniform1i(pBloomDown.u("uPicture"), 8);
        for (int i = 0; i < BLOOM_STEPS; i++) {
            glBindFramebuffer(GL_FRAMEBUFFER, bloomFbo[i]);
            glViewport(0, 0, bloomW[i], bloomH[i]);
            bindTexture(8, i == 0 ? shown : bloomTex[i - 1]);
            glUniform2f(pBloomDown.u("uTexel"), 1f / (i == 0 ? displayW : bloomW[i - 1]), 1f / (i == 0 ? displayH : bloomH[i - 1]));
            glUniform1f(pBloomDown.u("uThreshold"), i == 0 ? 0.86f : 0f);
            glDrawArrays(GL_TRIANGLES, 0, 3);
        }
        glEnable(GL_BLEND);
        glBlendFunc(GL_ONE, GL_ONE);
        if(cycle())unbindMultisample(10);
        glUseProgram(pBloomUp.id);
        glUniform1i(pBloomUp.u("uPicture"), 8);
        glUniform1f(pBloomUp.u("uStrength"), 0.8f);
        for (int i = BLOOM_STEPS - 1; i > 0; i--) {
            glBindFramebuffer(GL_FRAMEBUFFER, bloomFbo[i - 1]);
            glViewport(0, 0, bloomW[i - 1], bloomH[i - 1]);
            bindTexture(8, bloomTex[i]);
            glUniform2f(pBloomUp.u("uTexel"), 1f / bloomW[i], 1f / bloomH[i]);
            glDrawArrays(GL_TRIANGLES, 0, 3);
        }
        glDisable(GL_BLEND);
        mark("bloom");
        if (neural != null) WinterPresent.checkpoint(neural, 5);

        // onto the screen
        glBindFramebuffer(GL_DRAW_FRAMEBUFFER, savedDraw);
        glBindFramebuffer(GL_READ_FRAMEBUFFER, savedDraw);
        glViewport(savedViewport[0], savedViewport[1], savedViewport[2], savedViewport[3]);
        glUseProgram(pFinal.id);
        if(pFinal==finalII||pFinal==finalIII||pFinal==finalIV) stormFinal(time,gust);
        bindTexture(8, shown);
        bindTexture(9, bloomTex[0]);
        glUniform1i(pFinal.u("uPicture"), 8);
        glUniform1i(pFinal.u("uBloom"), 9);
        glUniform1f(pFinal.u("uBloomPower"), 0.42f * 0.5f);
        // The narrow menu lens opens smoothly into the walk (40-90 degrees, default 60).
        glUniform1f(pFinal.u("uOnFoot"), Math.max(0f, Math.min(1f, (camera[0] - 32f) / 8f)));
        glUniform2f(pFinal.u("uSize"), displayW, displayH);
        glUniform1f(pFinal.u("uTime"), time);
        glDrawArrays(GL_TRIANGLES, 0, 3);
        if(watch!=null&&watch.state.phase>0)watch.glare(displayW,displayH,depthTex);
        if(CPU_T)tickT(7);
        mark("final");
    }

    /**
     * The depth of field (the author, 2026-11-03): the eye focused at the point (u, v) of the
     * picture (0..1, from its bottom left) - a hero under the mouse, the narrator's arm before his
     * eyes; `power` 0..1, 0 all sharp (and nothing of it drawn); `band` how far off the focus
     * (|1 - focus / distance|) stays sharp; `depth` how far ahead the thing is when it is known (scene
     * units along the view; 0: the depth at the point - the author, 2026-11-03: the one asleep at the
     * counter, the point over his back fell on the far wall). Render thread, just before end(); the
     * frame eases the focus itself.
     */
    public void focus(float u, float v, float power, float band, float depth) {
        focusU = u;
        focusV = v;
        focusPower = power;
        focusTol = band;
        focusDepth = depth;
    }

    /** The picture made soft off the focus, or the picture as it is: the one the glow and the screen take. */
    private int depthOfField(float dt) {
        float power = focusPower;
        // The middle of the screen sees the counter while the arm rises.
        // Track the near surface between the watch and the bite in view space.
        boolean biteFocus=attach[12]!=0 && grip==null && (watch==null||watch.state.phase<=0);
        float wantDepth=focusDepth;
        if(biteFocus){
            float wx=attach[3]+.19f*(attach[6]-attach[3]);
            float wy=attach[4]+.19f*(attach[7]-attach[4]);
            float wz=attach[5]+.19f*(attach[8]-attach[5]);
            float z=-(view.m02()*wx+view.m12()*wy+view.m22()*wz+view.m32());
            if(z>NEAR+.045f)wantDepth=z-.025f;
            else biteFocus=false;
        }
        if(watch!=null&&watch.state.phase>0){
            WatchPose pose=watch.state;
            float glance=WatchGL.s(.17,.96,pose.glance);
            // The face is 40 cm away. Open the sharp band to the whole room
            // while looking up, so only the nearby wrist falls out of focus.
            power=WatchGL.s(.1,.77,pose.phase);
            focusDepth=U*(.4f+1.6f*glance);
            focusTol=.34f+.66f*glance;
        }
        if (power < 0.002f) {
            if(tune(TARGETS)&&dofTex!=0&&++idleFocusT>300){
                glDeleteFramebuffers(dofFbo);glDeleteTextures(dofTex);
                dofFbo=dofTex=idleFocusT=0;
            }
            focusFresh = true;
            return pictureTex;
        }
        // (it starts with the first hover over a hero, the journal, a sheet, the radio, the switch or a bag, or
        // with the narrator's look - mostly after the first frames' watch: its own two. What the game or
        // our unwatched passes left on the card meanwhile isn't its to answer for: the released game never
        // asks the card itself, one wrong call anywhere waits for whoever asks first - QA, 2026-11-04)
        idleFocusT=0;
        if(dofTex==0){
            glActiveTexture(GL_TEXTURE0+13);
            allocateFocusT();glBindTexture(GL_TEXTURE_2D,0);
        }
        if (!dofWatched) {
            dofWatched = true;
            if (watchFrames == 0) forgetCardErrors();
            watchFrames = Math.max(watchFrames, 2);
        }
        glBindVertexArray(noMeshVao);
        // where the eye is focused: the depth there, eased from the last (an eye takes ~0.3 s)
        int next = 1 - focusNow;
        glBindFramebuffer(GL_FRAMEBUFFER, focusFbo[next]);
        glViewport(0, 0, 1, 1);
        glUseProgram(pFocus.id);
        bindTexture(8, depthTex);
        bindTexture(9, focusTex[focusNow]);
        glUniform1i(pFocus.u("uDepth"), 8);
        glUniform1i(pFocus.u("uLast"), 9);
        glUniform2f(pFocus.u("uAt"), focusU, focusV);
        glUniform2f(pFocus.u("uSpread"), 0.006f * height / Math.max(1, width), 0.006f);
        glUniform1f(pFocus.u("uWant"), biteFocus ? wantDepth : focusDepth);
        glUniform1f(pFocus.u("uBlend"), biteFocus || focusFresh || dt <= 0f ? 1f : 1f - (float) Math.exp(-dt * 7f));
        glUniform1f(pFocus.u("uNear"), NEAR);
        glUniform1f(pFocus.u("uFar"), FAR);
        glDrawArrays(GL_TRIANGLES, 0, 3);
        focusNow = next;
        focusFresh = false;
        if(pDof==lensIV) filterLensIV();

        glBindFramebuffer(GL_FRAMEBUFFER, dofFbo);
        glViewport(0, 0, width, height);
        glUseProgram(pDof.id);
        if(pDof==lensIV) lensUniforms();
        bindTexture(8, pictureTex);
        bindTexture(9, depthTex);
        bindTexture(10, focusTex[focusNow]);
        glUniform1i(pDof.u("uPicture"), 8);
        glUniform1i(pDof.u("uDepth"), 9);
        glUniform1i(pDof.u("uFocus"), 10);
        glUniform2f(pDof.u("uTexel"), 1f / width, 1f / height);
        glUniform1f(pDof.u("uNear"), NEAR);
        glUniform1f(pDof.u("uFar"), FAR);
        glUniform1f(pDof.u("uPower"), Math.min(1f, power));
        // (pixels at 1080 lines, as the rest of the frame's)
        glUniform1f(pDof.u("uAperture"), (grip == null && watch == null ? DOF_APERTURE : 10f) * height / 1080f);
        glUniform1f(pDof.u("uMaxBlur"), (grip == null && watch == null ? DOF_MAX : 10f) * height / 1080f);
        glUniform1f(pDof.u("uTol"), focusTol);
        glDrawArrays(GL_TRIANGLES, 0, 3);
        if(pDof==lensIV&&garlandNow>.01f) discsIV(power);
        mark("dof");
        return dofTex;
    }

    // how soft: pixels (at 1080 lines) at |1 - focus / distance| of 1 past the sharp band, and at most
    // (half the first's: the author, 2026-11-03 - too strong)
    private static final float DOF_APERTURE = 6.5f, DOF_MAX = 4.5f;

    /** The radio's needle goes to `where` on its dial, 0..1 (a new track: the author, 2026-11-01). */
    public void needleTo(float where) {
        needleTarget = where;
    }

    public float needleWhere() {
        return needleTarget;
    }

    private float fanTurn, fanRate;

    private void moveThings(float time, float gust) {
        // (a hand on the dial: quick, then settling. Animations off, the time stands: at once)
        float needleDt = time - needleTime;
        needleTime = time;
        if (needleDt <= 0f) needleNow = needleTarget;
        else needleNow += (needleTarget - needleNow) * (1f - (float) Math.exp(-Math.min(0.1f, needleDt) * 3.5f));
        moveGarland(time, needleDt, gust);
        // 13 Dec, author. No power. A gust starts the blades and they coast to a stop.
        float dt = Math.min(.1f, Math.max(0f, needleDt));
        if(winter())paperWeather(dt);
        float incoming=gust;
        if(winter())gust=windVI.at(-3.7f);
        fanRate += (0.74f * gust * gust - fanRate) * dt * 1.6f;
        fanTurn = (fanTurn + dt * fanRate) % 6.2831855f;
        if (switchKick > 0f) {
            switchKickAt = time;
            switchKick = 0f;
        }
        for (int i = 0; i < moving.size(); i++) {
            Part p = moving.get(i);
            p.now.set(p.base);
            if(winter()){
                float z=p.base.m32()/U;
                gust=p.moves==DOOR?incoming:Math.min(1.13f,windVI.at(z)+.21f*windVI.surge(z));
            }
            if (restPlush != null && p.moves >= PLUSH) gripPose(p);
            else if (p.moves == PENCIL) {
                if (!pencilGone) movePencil(p, time, gust);
            } else if (p.moves == BOTTLE) {
                if (!bottleGone) moveBottle(p, time);
            } else if (p.moves == SWITCH) {
                // (on its lead, in the draught; a click sets it going. Its lead on the garland's torn end)
                p.now.set(tail).mul(p.base);
                float swing = (0.4f + 1.6f * gust) * (float) Math.sin(time * 1.9f + p.seed);
                float since = time - switchKickAt;
                if (switchKickAt >= 0f && since >= 0f && since < 3f) swing += 7f * (float) (Math.exp(-since * 1.6f) * Math.sin(since * 6.5f));
                p.now.rotateX((float) Math.toRadians(swing));
                p.now.rotateZ((float) Math.toRadians(0.6f * swing));
            } else if (p.moves == LAMP) {
                float swing = (0.6f * (p.base.m30()>0f ? Math.min(1f, 10f * gust) : 1f) + 2.6f * gust) * (float) Math.sin(time * 1.15f + p.seed);
                if(winter()){
                    float z=p.base.m32()/U;
                    swing+=2.11f*windVI.side(z)*gust;
                    p.now.rotateX((float)Math.toRadians(-2.87f*windVI.surge(z)));
                }
                p.now.rotateZ((float) Math.toRadians(swing));
                p.now.rotateX((float) Math.toRadians(0.5f * swing * Math.sin(time * 0.7f + p.seed)));
            } else if (p.moves == PAPER) {
                // (a gust lifts it, the wind's clock ripples it: nothing jumps when the gust changes)
                float flap = 0.75f + 0.25f * (float) (Math.sin(time * 9f + p.seed) * Math.sin(time * 5.3f + p.seed * 2f));
                p.lift = p.length * (0.04f + 0.45f * gust * gust) * flap;
                if(winter()&&p.paperVI!=null)p.lift*=looseVI.freeEdge(p.paperVI);
                p.phase = windIn * 6f + p.seed;
            } else if (p.moves == PINNED) {
                movePinned(p, time, gust);
            } else if (p.moves == NEEDLE) {
                p.now.translate(NEEDLE_FROM + needleNow * NEEDLE_SPAN, 0f, 0f);
            } else if (p.moves == PAGE) {
                movePage(p, time, gust);
            } else if (p.moves == DOOR) {
                p.now.rotateY((float) Math.toRadians(life.doorAngle(time, gust)));
            } else if (p.moves == 14 || p.moves == 15) {
                // WinterMenu supplies the wristwatch time even with arms lowered.
                double turns = dayV.hour() / (p.moves == 14 ? 1.0 : 12.0);
                p.now.rotateZ(p.seed - (float)(2.0 * Math.PI * (turns - Math.floor(turns))));
            } else if (p.moves == FAN) {
                p.now.rotateY(fanTurn);
            }
            p.now.normal(p.normalNow);
        }
    }

    // The sheets on the wall of the missing, each on its pin (the author, 2026-11-02): in the still air
    // their free edge trembles, a strong gust (from PINNED_GUST, all of it by PINNED_FULL) lifts it off
    // the wall and flaps it. Lifted as a loose sheet is (room.vert: uFlutter), the wall behind its face.
    private static final float PINNED_GUST = 0.5f, PINNED_FULL = 0.85f;

    private void movePinned(Part p, float time, float gust) {
        // (the seed from x and z: the sheets one over another would go together, so their heights too)
        float seed = p.seed + p.base.m31() * 5.3f;
        float tremble = (float) (Math.sin(time * 6.3f + seed) * Math.sin(time * 3.7f + seed * 1.3f));
        float k = Math.min(1f, Math.max(0f, (gust - PINNED_GUST) / (PINNED_FULL - PINNED_GUST)));
        k = k * k * (3f - 2f * k);
        float flap = 0.7f + 0.3f * (float) (Math.sin(time * 10f + seed) * Math.sin(time * 6.1f + seed * 2f));
        p.lift = p.length * (0.012f + 0.008f * tremble + 0.45f * k * flap);
        p.phase = windIn * 6f + seed;
    }

    // A strong gust turns the journal's pages over (the author, 2026-11-02): the gust from which it can
    // (about four a minute are past it, for some seconds each), how long a page takes (s). The stronger,
    // the sooner the next. Harness: -Dbar.page=0..1 holds one on its way.
    private static final float PAGE_GUST = 0.6f, PAGE_TIME = 0.8f;
    public static float pageHeld = -1f;
    private float pageNext;
    private float sourceSnow, targetSnow, paperWet;
    private void paperWeather(float dt){
        int k=BarShelter.cell(-2.86f,.68f);
        paperWet=(snowVI.shelves.get((BarShelter.S+k)*4)&255)/255f;
        if(windVI.cover()==0)paperWet=0;
        float flux=windVI.flakes*BarWind.ease((windVI.at(.68f)-.26f)/.58f)*windVI.cover()*.01f;
        float gain=dt*(.064f*flux-.00045f);
        sourceSnow=Math.min(paperWet,Math.max(0f,sourceSnow+gain));
        targetSnow=Math.min(paperWet,Math.max(0f,targetSnow+gain));
    }

    private void movePage(Part p, float time, float gust) {
        boolean folded=p.pageFrom<0f;
        if (pageHeld >= 0f && p == firstPage()) {
            p.pageFrom = time - pageHeld * PAGE_TIME;
        } else if (p.pageFrom < 0f && gust >= PAGE_GUST && time >= pageNext) {
            p.pageFrom = time;
            pagesTurned++;
            pageNext = time + 0.25f + cueIV() * (1.6f - 1.2f * gust);
        }
        if (p.pageFrom < 0f) return;
        if(folded){
            p.carriedSnow=sourceSnow;
            p.carriedWet=paperWet;
            sourceSnow=0;
        }
        float k = (time - p.pageFrom) / PAGE_TIME;
        if (k < 0f || k >= 1f) {
            targetSnow=0;
            p.pageFrom = -1f;
            return;
        }
        // (towards the right as the camera sees it: the author, 2026-11-02, back from jar 109's other way)
        p.pageAngle = (float) Math.PI * k * k * (3f - 2f * k);
        p.pageLag = 0.9f * (float) Math.sin(Math.PI * k);
    }

    private Part firstPage() {
        for (int i = 0; i < moving.size(); i++) {
            if (moving.get(i).moves == PAGE) return moving.get(i);
        }
        return null;
    }

    // The garland on the back wall, its switch on the torn end (the author, 2026-11-02): one bulb of about
    // two gives its colour to the room (MenuGen's bar_garland), an old set's warm colours whatever the glass;
    // two broad lamps are what the wall and the ceiling give back, a warmth over the room. No shadows of
    // its own, as the room's other lamps. {x, y, z in metres, the colour, reach, strength}.
    // Lit: it stutters first, an old set catching. The halos: every live bulb (bulb.vert).
    private static final float GARLAND_EMIT = 7f;
    private static final float[][] GARLAND_LAMPS = new float[13][];
    private static final FloatBuffer BULB_COLS = BufferUtils.createFloatBuffer(30 * 3);
    // the live bulbs' halos where they hang still, metres (sway: where the draught has them)
    private static final float[] BULB_REST = new float[30 * 3];
    private static int bulbCount;
    private static float bulbX(int n) {
        return n >= 24 ? 2.2f + (n - 24) * 0.04f : -5.8f + (n / 6) * 2f + (n % 6) / 6f * 2f;
    }
    private static float bulbY(int n) {
        return n >= 24 ? 2.95f - (n - 24) * 0.22f : 2.95f - 0.28f * (float) Math.sin((n % 6) / 6f * Math.PI);
    }
    static {
        float[][] colours = {{1f, 0.14f, 0.04f}, {0.3f, 0.72f, 0.1f}, {1f, 0.52f, 0.1f}, {0.3f, 0.3f, 0.42f}};
        float[][] glass = {{1f, 0.12f, 0.05f}, {0.15f, 0.8f, 0.2f}, {1f, 0.6f, 0.12f}, {0.2f, 0.35f, 1f}};
        int[] lit = {0, 2, 5, 7, 10, 12, 15, 17, 20, 22, 24};
        for (int i = 0; i < lit.length; i++) {
            int n = lit[i];
            float[] c = colours[n % 4];
            GARLAND_LAMPS[i] = new float[] {bulbX(n), bulbY(n) - 0.04f, -7.8f, c[0], c[1], c[2], 4f, 2.2f};
        }
        GARLAND_LAMPS[11] = new float[] {-3.2f, 1.9f, -5.8f, 1f, 0.58f, 0.26f, 6f, 0.3f};
        GARLAND_LAMPS[12] = new float[] {0.4f, 1.9f, -5.8f, 1f, 0.58f, 0.26f, 6.5f, 0.34f};
        for (int n = 0; n < 30; n++) {
            if (n % 5 == 3) continue;   // (every fifth is dead: MenuGen)
            float[] c = glass[n % 4];
            BULB_REST[bulbCount * 3] = bulbX(n);
            BULB_REST[bulbCount * 3 + 1] = bulbY(n) - 0.035f;
            BULB_REST[bulbCount * 3 + 2] = -7.9f;
            BULB_COLS.put(c[0]).put(c[1]).put(c[2]);
            bulbCount++;
        }
        BULB_COLS.flip();
    }

    // The pencil by the journal (the author, 2026-11-02): one strong gust, some time in, rolls it off
    // the counter's edge towards the camera, and it falls. Back with the scene built anew. In metres.
    private static final float PENCIL_GUST = 0.8f, PENCIL_EDGE = 0.26f, PENCIL_ROLL = 0.9f, PENCIL_RADIUS = 0.0055f;
    public static float pencilHeld = -1f;
    private float pencilFrom = -1f, pencilAfter = -1f;
    private boolean pencilGone;

    private void movePencil(Part p, float time, float gust) {
        if (pencilHeld >= 0f) {
            pencilFrom = time - pencilHeld;
        } else if (pencilFrom < 0f) {
            if (pencilAfter < 0f || time < pencilAfter - 200f) pencilAfter = time + 25f + cueIV() * 45f;
            if (time < pencilAfter || gust < PENCIL_GUST) return;
            pencilFrom = time;
            pencilFalls++;
        }
        float t = time - pencilFrom;
        float toEdge = (float) Math.sqrt(2f * PENCIL_EDGE / PENCIL_ROLL);
        float fall = Math.max(0f, t - toEdge);
        float z = fall <= 0f ? 0.5f * PENCIL_ROLL * t * t : PENCIL_EDGE + PENCIL_ROLL * toEdge * fall;
        float y = -4.9f * fall * fall;
        if (y < -1.3f) {
            pencilGone = true;
            return;
        }
        p.now.translateLocal(0f, y * U, z * U);
        p.now.rotateZ(fall * 7f);
        p.now.rotateX(z / PENCIL_RADIUS);
    }

    // The whiskey bottle the one asleep at the counter swats off it (the author, 2026-11-02): it tips
    // over away from his hand (towards +x, his left) in BOTTLE_TIP s - knocked: already going at the
    // start, faster as it goes (it set off slowly as if on its own, the swat redone the same day) -, rolls towards the camera on its
    // side and over the counter's edge BOTTLE_EDGE m on, falls the counter's height and breaks: gone
    // till the room is built anew. In metres. Harness: -Dbar.bottle=seconds holds it on its way.
    private static final float BOTTLE_R = 0.0432f, BOTTLE_TIP = 0.3f, BOTTLE_ROLL = 0.55f, BOTTLE_EDGE = 0.335f, COUNTER_TOP = 1.1f;
    public static float bottleHeld = -1f;
    private float bottleFrom = -1f;
    private volatile boolean bottleAsked;
    private boolean bottleGone;
    private volatile int bottleBreaks;

    /** The hand goes through the bottle (main thread): over it goes, on the next frame. */
    public void bottleKnock() {
        bottleAsked = true;
    }

    public int bottleBreaks() {
        return bottleBreaks;
    }

    private void moveBottle(Part p, float time) {
        if (bottleHeld >= 0f) {
            bottleFrom = time - bottleHeld;
        } else if (bottleFrom < 0f) {
            if (!bottleAsked) return;
            bottleAsked = false;
            bottleFrom = time;
        }
        float t = time - bottleFrom, r = BOTTLE_R * U;
        if (t < BOTTLE_TIP) {
            // (over its foot's edge on the far side from the hand)
            float k = t / BOTTLE_TIP;
            p.now.translate(r, 0f, 0f).rotateZ((float) Math.toRadians(-90f * (0.4f * k + 0.6f * k * k))).translate(-r, 0f, 0f);
            return;
        }
        float s = t - BOTTLE_TIP, toEdge = BOTTLE_EDGE / BOTTLE_ROLL;
        float fall = Math.max(0f, s - toEdge);
        float z = BOTTLE_ROLL * s;
        float y = -4.9f * fall * fall;
        if (y < -(COUNTER_TOP - BOTTLE_R)) {
            bottleGone = true;
            bottleBreaks++;
            return;
        }
        // (lying along x at its radius' height: rolling on it towards the camera, tumbling as it falls)
        float spin = z / BOTTLE_R + fall * 5f;
        p.now.translate(0f, y * U, z * U)
            .translate(0f, r, 0f).rotateX(spin).translate(0f, -r, 0f)
            .translate(r, 0f, 0f).rotateZ((float) Math.toRadians(-90f)).translate(-r, 0f, 0f);
    }

    // (how many pages have begun to turn, pencils to roll: for the sound, on the main thread)
    private volatile int pagesTurned, pencilFalls;

    public int pagesTurned() {
        return pagesTurned;
    }

    public int pencilFalls() {
        return pencilFalls;
    }

    private volatile boolean switchLit;

    /** The mouse on the garland's switch: its case stands out of the dark. */
    public void switchLit(boolean lit) {
        switchLit = lit;
    }

    private volatile boolean garlandOn;
    private volatile boolean wickLow;
    private float wickDown;

    public void wick(boolean low) {
        wickLow = low;
    }
    private float garlandK, garlandNow, garlandSince;
    private volatile float switchKick;
    private float switchKickAt = -1f;

    /** The garland's switch: on or off; `at once`, as the scene is built, no click in it. */
    public void garland(boolean on, boolean atOnce) {
        garlandOn = on;
        if (atOnce) {
            garlandK = on ? 1f : 0f;
            garlandNow = garlandK;
            garlandSince = -10f;
        } else {
            switchKick = 1f;
        }
    }

    private void moveGarland(float time, float dt, float gust) {
        float target = wickLow ? 1f : 0f;
        wickDown += (target - wickDown) * (dt <= 0f ? 1f : Math.min(1f, 11f * dt));
        if (dt <= 0f) {
            garlandK = garlandOn ? 1f : 0f;
        } else {
            float to = garlandOn ? 1f : 0f;
            if (garlandK != to) {
                if (garlandK == 0f) garlandSince = time;
                garlandK = to > garlandK ? Math.min(to, garlandK + dt / 0.14f) : Math.max(to, garlandK - dt / 0.1f);
            }
        }
        float age = time - garlandSince;
        float stutter = garlandOn && age >= 0f && age < 0.3f && Math.sin(age * 70f) < 0f ? 0.4f : 1f;
        // (a draught on the old wire: hardly more than a breath)
        garlandNow = cycle() ? garlandK*garlandK*(3f-2f*garlandK)*(1f-.009f*gust)
                  : garlandK * stutter * (1f - 0.05f * gust * (0.5f + 0.5f * (float) Math.sin(time * 23f)));

        // Older passes expose a single dimmer for the entire mesh.
        if (!cycle() && garlandNow > 0f)
            garlandNow *= (GarlandPalette.colour == null ? 1f : .4f);

        // (the swags out from the wall, never into it: a breath in the still air, a gust pushes them out
        // and they swing; each its own beat. Seen from the front that is hardly anything, so their middles
        // go along the wall too. Along the wall the end swings little - the switch on it keeps in the
        // mouse's place for it, B:switchRect)
        for (int k = 0; k < 4; k++) {
            float w = time * (1.25f + 0.17f * k) + k * 2.1f;
            float swing = 0.8f * (float) Math.sin(w) + 0.2f * (float) Math.sin(w * 2.7f + 1.3f);
            if(winter())gust=windVI.at(-7.84f+.94f*k);
            swag[k] = (float) Math.toRadians((2f + 10f * gust) + (2f + 6f * gust) * swing);
            if(winter())swag[k]+=bendVI[k];
            swagSide[k] = (0.015f + 0.06f * gust) * (float) Math.sin(time * (0.95f + 0.13f * k) + k * 1.7f + 0.6f);
        }
        tailOut = (float) Math.toRadians((0.8f + 6f * gust) + (1.2f + 4f * gust) * (float) Math.sin(time * 1.4f + 1.7f));
        tailSide = (float) Math.toRadians((0.6f + 2.4f * gust) * (float) Math.sin(time * 1.05f + 0.4f));
        tail.identity().translate(TAIL_X * U, HOOK_Y * U, GARLAND_Z * U).rotateZ(tailSide).rotateX(-tailOut)
            .translate(-TAIL_X * U, -HOOK_Y * U, -GARLAND_Z * U);
        if (garlandNow > 0f) {
            garlandAt();
            if (!cycle()) {
                discTintV.clear();
                for(int k=0;k<bulbCount*3;k++)
                    discTintV.put(GarlandPalette.colour==null ? BULB_COLS.get(k) : GarlandPalette.colour[k%3]);
                discTintV.flip();
            }
        }
    }

    /** Its lights and halos where the draught has them (at rest before the first frame). */
    private void garlandAt() {
        for (int i = 0; i < 11; i++) {
            float[] g = GARLAND_LAMPS[i];
            sway(g[0], g[1], g[2], lampsAt, i * 3);
        }
        for (int i = 11; i < GARLAND_LAMPS.length; i++) {
            float[] g = GARLAND_LAMPS[i];
            lampsAt[i * 3] = g[0] * U;
            lampsAt[i * 3 + 1] = g[1] * U;
            lampsAt[i * 3 + 2] = g[2] * U;
        }
        bulbsNow.clear();
        for (int i = 0; i < bulbCount; i++) {
            sway(BULB_REST[i * 3], BULB_REST[i * 3 + 1], BULB_REST[i * 3 + 2], swayed, 0);
            bulbsNow.put(swayed[0]).put(swayed[1]).put(swayed[2]);
        }
        bulbsNow.flip();
    }

    // The garland in the draught (the author, 2026-11-02: В«РїРѕРєР°С‡РёРІР°РЅРёРµ РіРёСЂР»СЏРЅРґ РЅР° РІРµС‚СЂСѓВ»): room.vert's sway,
    // for what is drawn of it apart - its halos and its light. Its hooks' line, the prop's z (kb_garland), metres.
    private static final float HOOK_Y = 2.95f, TAIL_X = 2.2f, GARLAND_Z = -7.92f;
    private final float[] swag = new float[4], swagSide = new float[4];
    private float tailOut, tailSide;
    private final Matrix4f tail = new Matrix4f();
    private final float[] lampsAt = new float[13 * 3];
    private final float[] swayed = new float[3];
    private final FloatBuffer bulbsNow = BufferUtils.createFloatBuffer(30 * 3);
    {
        garlandAt();
    }

    /** A point of the garland where it hangs still (metres, the room's z) where the draught has it now, scene units into out at o. */
    private void sway(float x, float y, float z, float[] out, int o) {
        float a, b = 0f;
        if (x > TAIL_X || (x > 2.165f && y < 2.92f)) {
            float r = (float) Math.hypot(x - TAIL_X, y - HOOK_Y);
            float k = Math.min(1f, r / 0.15f);
            k = k * k * (3f - 2f * k);
            a = tailOut * k;
            b = tailSide * k;
        } else {
            float t = Math.max(0f, Math.min(3.999f, (x + 5.8f) / 2f));
            int i = (int) t;
            float m = (float) Math.sin((t - i) * Math.PI);
            a = swag[i] * m;
            x += swagSide[i] * m;
        }
        float c = (float) Math.cos(a), s = (float) Math.sin(a);
        float dy = y - HOOK_Y, dz = z - GARLAND_Z;
        float nx = x, ny = HOOK_Y + dy * c + dz * s, nz = -dy * s + dz * c;
        if (b != 0f) {
            c = (float) Math.cos(b);
            s = (float) Math.sin(b);
            float ex = x - TAIL_X, ey = ny - HOOK_Y;
            nx = TAIL_X + ex * c - ey * s;
            ny = HOOK_Y + ex * s + ey * c;
        }
        out[o] = nx * U;
        out[o + 1] = ny * U;
        out[o + 2] = (nz + GARLAND_Z) * U;
    }

    /** room.vert / shadow.vert: the garland's sway for this part, or none. */
    private void swayOn(Program p, Part part) {
        if (part.moves != GARLAND && part.moves != SWAG) return;
        glUniform4f(p.u("uSwag"), swag[0], swag[1], swag[2], swag[3]);
        glUniform4f(p.u("uSwagSide"), swagSide[0], swagSide[1], swagSide[2], swagSide[3]);
        glUniform3f(p.u("uTail"), tailOut, tailSide, 1f);
    }

    private void swayOff(Program p, Part part) {
        if (part.moves == GARLAND || part.moves == SWAG) glUniform3f(p.u("uTail"), 0f, 0f, 0f);
    }

    /**
     * What the garland gives a hero at x y z (units): the sum of its lamps as one, into `out`:
     * direction towards it (not normal), colour. Zero: nothing reaches there.
     */
    public void garlandLight(float x, float y, float z, float[] out) {
        for (int i = 0; i < 6; i++) out[i] = 0f;
        if (garlandNow <= 0f) return;
        for (int i = 0; i < GARLAND_LAMPS.length; i++) {
            float[] g = GARLAND_LAMPS[i];
            float dx = lampsAt[i * 3] - x, dy = lampsAt[i * 3 + 1] - y, dz = lampsAt[i * 3 + 2] - z;
            float d = (float) Math.sqrt(dx * dx + dy * dy + dz * dz);
            float fall = 1f - d / (g[6] * U);
            if (fall <= 0f) continue;
            float w = fall * fall * g[7] * garlandNow;
            float at = w / Math.max(0.001f, d);
            out[0] += dx * at;
            out[1] += dy * at;
            out[2] += dz * at;
            float[] solid = GarlandPalette.colour;
            for(int j=0;j<3;j++) out[3+j] += (solid==null ? g[3+j] : solid[j]) * w;
        }
    }

    private void updateShadow() {
        glDisable(GL_BLEND);
        glEnable(GL_DEPTH_TEST);
        glDepthFunc(GL_LESS);
        glDepthMask(true);
        glColorMask(false, false, false, false);
        glViewport(0, 0, shadowW, shadowH);
        glUseProgram(pShadow.id);
        uniform(pShadow.u("uLightViewProj"), lightMatrix);
        glUniform1i(pShadow.u("uTexture"), 8);
        if (!shadowBuilt) {
            shadowReadyT=false;
            glBindFramebuffer(GL_FRAMEBUFFER, shadowStaticFbo);
            float clearDepth = glGetFloat(GL_DEPTH_CLEAR_VALUE);
            glClearDepth(1);
            glClear(GL_DEPTH_BUFFER_BIT);
            glClearDepth(clearDepth);
            uniform(pShadow.u("uModel"), identity);
            for (int i = 0; i < still.size(); i++) {
                Part p = still.get(i);
                if (p.glass || p.outside) continue;
                bindTexture(8, p.textureId);
                glBindVertexArray(p.vao);
                glDrawElements(GL_TRIANGLES, p.indexCount, GL_UNSIGNED_INT, 0);
            }
            shadowBuilt = true;
        }
        glBindFramebuffer(GL_READ_FRAMEBUFFER, shadowStaticFbo);
        glBindFramebuffer(GL_DRAW_FRAMEBUFFER, shadowNowFbo);
        restoreShadowT();
        glBindFramebuffer(GL_FRAMEBUFFER, shadowNowFbo);
        for (int i = 0; i < moving.size(); i++) {
            Part p = moving.get(i);
            if (p.hidden || p.glass || (p.moves == PAGE && p.pageFrom < 0f) || (p.moves == PENCIL && pencilGone) || (p.moves == BOTTLE && bottleGone)) continue;
            uniform(pShadow.u("uModel"), p.now);
            bindTexture(8, p.textureId);
            glBindVertexArray(p.vao);
            if (p.moves == PAPER || p.moves == PINNED) glUniform3f(pShadow.u("uFlutter"), p.lift, p.phase, p.length);
            if (p.moves == PAGE) glUniform3f(pShadow.u("uPage"), p.pageAngle, p.pageLag, p.length);
            swayOn(pShadow, p);
            glDrawElements(GL_TRIANGLES, p.indexCount, GL_UNSIGNED_INT, 0);
            swayOff(pShadow, p);
            if (p.moves == PAPER || p.moves == PINNED) glUniform3f(pShadow.u("uFlutter"), 0f, 0f, 0f);
            if (p.moves == PAGE) glUniform3f(pShadow.u("uPage"), 0f, 0f, 0f);
        }
        bindTexture(8, white1);
        for (int h = 0; h < HEROES; h++) drawCapsules(pShadow, heroCaps, h * CAPSULES * CAPSULE, heroCount[h], null, false);
        glColorMask(true, true, true, true);
        glDisable(GL_DEPTH_TEST);
    }

    private void fillLampsT(float time,float gust){
        lampPos.clear();
        lampCol.clear();
        // (the door shut: the floor before it has no light to give back; QA, 2026-10-31)
        float doorFill = 0.15f + 0.85f * life.doorLetsIn(lastTime, gust);
        for (float[] f : FILLS) {
            lampPos.put(f[0] * U).put(f[1] * U).put(f[2] * U).put(f[4] * U);
            float k = f[3] * (1f + 0.14f * gust);
            if (f == FILLS[DOOR_FILL]) k *= doorFill;
            lampCol.put(FILL_COLOR[0] * k).put(FILL_COLOR[1] * k).put(FILL_COLOR[2] * k);
        }
        if (emberGlow >= 0) {
            // 21 Dec, author. The coal is millimetres across. Only a draw reaches the face.
            float k = (.018f + .225f * emberGlow*emberGlow) * emberShown*coalNight();
            lampPos.put(emberX).put(emberY).put(emberZ).put((.06f + .135f * emberGlow) * U);
            lampCol.put(k).put((.12f+.19f*emberGlow)*k).put((.024f+.045f*emberGlow)*k);
        }
        // Author, 21 Dec. Keep light indices stable without a burner on the shelf.
        lampPos.put(-1.52f * U).put(1.22f * U).put(3.80f * U).put(2.48f * U);
        lampCol.put(0f).put(0f).put(0f);
        if (garlandNow > 0f) {
            for (int i = 0; i < GARLAND_LAMPS.length; i++) {
                float[] g = GARLAND_LAMPS[i];
                float k = g[7] * garlandNow;
                lampPos.put(lampsAt[i * 3]).put(lampsAt[i * 3 + 1]).put(lampsAt[i * 3 + 2]).put(g[6] * U);
                float[] solid = GarlandPalette.colour;
                for(int j=0;j<3;j++) lampCol.put((solid==null ? g[3+j] : solid[j]) * k);
                }
        }
        lampPos.flip();lampCol.flip();
    }

    private void bindRoomT(float time,float gust,boolean best){
        useRoom(pRoom);
        float[] dye = GarlandPalette.colour;
        float fir = garlandNow * (cycle() ? dayV.wireGain : 1f);
        if(dye == null) glUniform4f(pRoom.u("uTreeWire"),0f,0f,0f,fir);
        else glUniform4f(pRoom.u("uTreeWire"),dye[0],dye[1],dye[2],fir*(cycle() ? .8f : 1.6f));
        bindTexture(9, shadowNow);
        glUniform1i(pRoom.u("uShadow"), 9);
        uniform(pRoom.u("uLightViewProj"), lightMatrix);
        sunDirectionV(pRoom);
        float breath = 1f + 0.26f * gust;
        if(cycle())glUniform3fv(pRoom.u("uSky"),dayV.sky);
        else glUniform3f(pRoom.u("uSky"), SKY[0] * breath, SKY[1] * breath, SKY[2] * breath);
        glUniform2f(pRoom.u("uSplit"), SPLIT_A, SPLIT_B);
        glUniform3f(pRoom.u("uOpenPower"), OPEN_POWER[0], OPEN_POWER[1], OPEN_POWER[2]);
        glUniform1f(pRoom.u("uWallZ"), WALL_Z);
        glUniform3f(pRoom.u("uShadowScale"), shadowUvX, shadowUvY, shadowDepthRange);
        glUniform3f(pRoom.u("uEye"), eye.x, eye.y, eye.z);
        glUniform1f(pRoom.u("uClock"), time);
        glUniform1f(pRoom.u("uWickDown"), wickDown);
        glUniform3f(pRoom.u("uHemiSky"), HEMI_SKY[0], HEMI_SKY[1], HEMI_SKY[2]);
        glUniform3f(pRoom.u("uHemiGround"), HEMI_GROUND[0], HEMI_GROUND[1], HEMI_GROUND[2]);
        int lamps=lampPos.remaining()/4;
        glUniform1i(pRoom.u("uLampsShining"), 1 + (garlandNow > 0f ? GARLAND_LAMPS.length : 0));
        glUniform4fv(pRoom.u("uLampPos"), lampPos);
        glUniform3fv(pRoom.u("uLampCol"), lampCol);
        glUniform1i(pRoom.u("uLamps"), lamps);
        glUniform1i(pRoom.u("uSearch"), best ? 10 : 6);
        glUniform1i(pRoom.u("uSoften"), best ? 20 : 8);
        stageRoom(pRoom);
        if((lighting&EXTRA)!=0) stormRoom(time,gust);
        if(activeIV()) bindingsIV();
        else if((lighting&THIRD)!=0) rayRoom(pRoom);
        if(winter())roomBeginVI();
    }

    private void useRoom(Program p) {
        glUseProgram(p.id);
        uniform(p.u("uViewProj"), viewProj);
        glUniform1i(p.u("uTexture"), 12);
    }

    private void drawParts(Program p, boolean glass) {
        boolean tailored=surfacesT&&p==roomIV;
        boolean solid=surfacesT&&p==zBankVI;
        if(solid){solidEyeT(viewProj);glUseProgram(p.id);}
        int current=p.id;
        boolean cameraT=haveListsT&&(p==roomIV||p==zBankVI||p==pGlass);
        uniform(p.u("uModel"), identity);
        uniform3(p.u("uNormalMat"), identity3);
        for (int i = 0; i < still.size(); i++) {
            Part part = still.get(i);
            if((part==firsLegacy&&winter())||(part==streetMesh&&!winter()))continue;
            if (part.glass != glass || (p==reflectedII && part.varnishCount==0)) continue;
            if(p==reflectedII){
                bindTexture(12,part.textureId);glBindVertexArray(part.vao);
                glBindBuffer(GL_ELEMENT_ARRAY_BUFFER,part.varnishIndex);
                glDrawElements(GL_TRIANGLES,part.varnishCount,GL_UNSIGNED_INT,0);
                glBindBuffer(GL_ELEMENT_ARRAY_BUFFER,part.ibo);
                continue;
            }
            boolean filtered=cameraT&&part.batchesT!=null;
            if(filtered&&part.batchesT.submitted==0)continue;
            if(part==streetMesh&&p==roomIV){
                if(current!=p.id&&earlyT)glDepthMask(true);
                if(profile)mark("interior");
                paintStreet(part,filtered);
                glUseProgram(p.id);current=p.id;
                continue;
            }
            if(tailored){
                Program typed=bySurfaceT[part.surfaceT];
                int next=typed!=null?typed.id:p.id;
                if(current!=next){
                    if(earlyT&&(current==p.id||next==p.id))glDepthMask(next==p.id);
                    glUseProgram(next);current=next;
                }
            }
            if(solid){
                int next=part.depthSolidT?zSolidT.id:p.id;
                if(current!=next){glUseProgram(next);current=next;}
            }
            if (part.outside&&current==p.id) glUniform1i(p.u("uYard"), 1);
            Program edition=null;
            if(part==copies&&(p==roomIV||p==zBankVI)&&winter()){
                edition=current==p.id?p:bySurfaceT[part.surfaceT];
                glUniform1i(edition.u("uLocalPage"),3);
            }
            bindTexture(12,edition==null?part.textureId:debrisVI.part.textureId);
            glBindVertexArray(part.vao);
            if(filtered)drawListT(part);
            else if(part.serviceCount!=0&&fifthActive&&(p==roomIV||p==depthII||p==zRoom||p==zBankVI)){
                glBindBuffer(GL_ELEMENT_ARRAY_BUFFER,part.serviceIndex);
                glDrawElements(GL_TRIANGLES,part.indexCount-part.serviceCount,GL_UNSIGNED_INT,0L);
                glBindBuffer(GL_ELEMENT_ARRAY_BUFFER,part.ibo);
            }else glDrawElements(GL_TRIANGLES, part.indexCount, GL_UNSIGNED_INT, 0);
            if(edition!=null)glUniform1i(edition.u("uLocalPage"),0);
            if (part.outside&&current==p.id) glUniform1i(p.u("uYard"), 0);
        }
        if(current!=p.id){if(earlyT)glDepthMask(true);glUseProgram(p.id);}
        if(profile&&p==pRoom)mark("static");
        if(winter()&&p==roomIV)roomEndVI();
        Program normalT=p;
        boolean propsT=tailored&&earlyT;
        for (int i = 0; i < moving.size(); i++) {
            Part part = moving.get(i);
            if(cameraT&&!part.onScreenT)continue;
            if(part==cordV.mesh && normalT!=roomIV)continue; // keep the wall behind the glass in the depth prepass
            if(p==reflectedII && !aboveVarnish(part))continue;
            if (part.hidden || part.glass != glass || (part.moves == PAGE && part.pageFrom < 0f) || (part.moves == PENCIL && pencilGone) || (part.moves == BOTTLE && bottleGone)) continue;
            if(propsT){
                Program selectT=part.propT?bySurfaceT[MIXED_T]:normalT;
                if(selectT!=p){
                    p=selectT;glUseProgram(p.id);glDepthMask(p==normalT);
                    if(p!=normalT){
                        glUniform1i(p.u("uCanSettle6"),0);
                        glUniform1i(p.u("useTable6"),0);
                    }
                }
            }
            uniform(p.u("uModel"), part.now);
            uniform3(p.u("uNormalMat"), part.normalNow);
            boolean catchSnow=winter()&&normalT==roomIV&&
                (part.moves==PENCIL||part.moves==BOTTLE||part.moves==PAGE);
            if(catchSnow)glUniform1i(p.u("uCanSettle6"),1);
            boolean furSnow=normalT==roomIV&&part.moves==PLUSH&&winter()&&plushSnow!=null;
            if(furSnow)glUniform1f(p.u("uNapSnow6"),plushSnow.frost);
            boolean grainSnow=normalT==roomIV&&plushSnow!=null&&part==plushSnow.shell;
            if(grainSnow)glUniform1i(p.u("uNapGrain6"),1);
            if(catchSnow&&part.moves==PAGE)glUniform4f(p.u("uSheet6"),part.carriedSnow,0,part.carriedWet,1);
            if(profile&&part==cordV.mesh&&p==pRoom)mark("props");
            boolean localPage=part.paperVI!=null&&(normalT==roomIV||normalT==zBankVI)&&winter();
            if(localPage){
                glUniform1i(p.u("uLocalPage"),part.base.m30()<1.8f*U?1:2);
                bindTexture(12,debrisVI.part.textureId);
            }else if(part==cordV.mesh && p==roomIV && cycle())refractorV(p);
            else bindTexture(12, part.textureId);
            glBindVertexArray(part.vao);
            if (part.moves == PAPER || part.moves == PINNED) glUniform3f(p.u("uFlutter"), part.lift, part.phase, part.length);
            if (part.moves == PAGE) glUniform3f(p.u("uPage"), part.pageAngle, part.pageLag, part.length);
            if (part.moves == GARLAND) {
                glUniform1f(p.u("uEmit"), GARLAND_EMIT * garlandNow);
                float[] dye = GarlandPalette.colour;
                if (dye!=null) glUniform3f(p.u("uSolidWire"),dye[0],dye[1],dye[2]);
            }
            if (part.moves == SWITCH && switchLit) glUniform1f(p.u("uEmit"), 1.6f);
            swayOn(p, part);
            glDrawElements(GL_TRIANGLES, part.indexCount, GL_UNSIGNED_INT, 0);
            swayOff(p, part);
            if(catchSnow)glUniform1i(p.u("uCanSettle6"),0);
            if(furSnow)glUniform1f(p.u("uNapSnow6"),0);
            if(grainSnow)glUniform1i(p.u("uNapGrain6"),0);
            if(catchSnow&&part.moves==PAGE)glUniform4f(p.u("uSheet6"),sourceSnow,targetSnow,paperWet,0);
            if(localPage)glUniform1i(p.u("uLocalPage"),0);
            if (part.moves == GARLAND && GarlandPalette.colour!=null) glUniform3f(p.u("uSolidWire"),0f,0f,0f);
            if (part.moves == GARLAND || part.moves == SWITCH) glUniform1f(p.u("uEmit"), 0f);
            if (part.moves == PAPER || part.moves == PINNED) glUniform3f(p.u("uFlutter"), 0f, 0f, 0f);
            if (part.moves == PAGE) glUniform3f(p.u("uPage"), 0f, 0f, 0f);
        }
        if(p!=normalT){glUseProgram(normalT.id);glDepthMask(true);}
    }

    /**
     * Capsules from `caps` (from `at`, `count` of them), each a cylinder and its two round ends; through
     * `place` first if there is one. Lit (the room's program) needs the normals' matrix too.
     */
    private void drawCapsules(Program p, float[] caps, int at, int count, Matrix4f place, boolean lit) {
        int model = p.u("uModel"), normals = lit ? p.u("uNormalMat") : -1;
        for (int i = 0; i < count; i++) {
            int c = at + i * CAPSULE;
            capA.set(caps[c], caps[c + 1], caps[c + 2]);
            capB.set(caps[c + 3], caps[c + 4], caps[c + 5]);
            float r = caps[c + 6];
            if (place != null) {
                place.transformPosition(capA);
                place.transformPosition(capB);
            }
            capB.sub(capA, capD);
            float length = capD.length();
            if (length > 1e-4f) {
                capTurn.rotationTo(0, 1, 0, capD.x / length, capD.y / length, capD.z / length);
                capsule.translation(capA).rotate(capTurn).scale(r, length, r);
                drawUnit(cylinder, model, normals);
            }
            capsule.translation(capA).scale(r);
            drawUnit(sphere, model, normals);
            capsule.translation(capB).scale(r);
            drawUnit(sphere, model, normals);
        }
    }

    private void drawUnit(Part mesh, int model, int normals) {
        if(mvCapsules)velocityCapsule();
        uniform(model, capsule);
        if (normals >= 0) {
            capsule.normal(capsuleNormal);
            uniform3(normals, capsuleNormal);
        }
        glBindVertexArray(mesh.vao);
        glDrawElements(GL_TRIANGLES, mesh.indexCount, GL_UNSIGNED_INT, 0);
    }

    /** The dead out in the snow: each its own way along, its clip's frame by the ground it covered. */
    private void drawWalkers(Program p, boolean seen) {
        if (!standInWalkers) return;
        int alpha = seen ? p.u("uAlpha") : -1;
        for (float[] w : WALKERS) {
            int clip = (int) w[4];
            float cycle = walkCycle[clip * 2], speed = walkCycle[clip * 2 + 1] * w[3];
            float span = WALK_TO - WALK_FROM;
            float along = ((w[1] - WALK_FROM) + w[2] * speed / U * lastTime) % span;
            if (along < 0) along += span;
            float x = WALK_FROM + along;
            ArrayList<float[]> frames = walkFrames[clip];
            float phase = (lastTime * w[3] / cycle + w[1] * 0.37f) % 1f;
            if (phase < 0) phase += 1f;   // (a start left of 0, early on the clock: QA, 2026-10-31)
            float[] caps = frames.get(Math.min(frames.size() - 1, (int) (phase * frames.size())));
            figure.translation(x * U, 0, w[0] * U).rotateY((float) Math.toRadians(w[2] > 0 ? 90 : -90));
            if (seen) {
                // (further out, fainter in the snow)
                float k = (float) Math.exp(-(WALL_Z / U - w[0] - 3f) / 7f);
                glUniform1f(alpha, Math.min(0.62f, 0.62f * k));
            }
            drawCapsules(p, caps, 0, caps.length / CAPSULE, figure, seen);
        }
    }

    private Part unitCylinder() {
        Part p = new Part();
        int n = 12;
        for (int i = 0; i <= n; i++) {
            double a = 2 * Math.PI * i / n;
            float x = (float) Math.cos(a), z = (float) Math.sin(a);
            vertex(p, x, 0, z, x, 0, z);
            vertex(p, x, 1, z, x, 0, z);
        }
        for (int i = 0; i < n; i++) {
            int a = i * 2;
            index(p, a, a + 1, a + 3);
            index(p, a, a + 3, a + 2);
        }
        return p;
    }

    private Part unitSphere() {
        Part p = new Part();
        int rings = 6, n = 12;
        for (int r = 0; r <= rings; r++) {
            double v = Math.PI * r / rings;
            for (int i = 0; i <= n; i++) {
                double a = 2 * Math.PI * i / n;
                float x = (float) (Math.sin(v) * Math.cos(a)), y = (float) Math.cos(v), z = (float) (Math.sin(v) * Math.sin(a));
                vertex(p, x, y, z, x, y, z);
            }
        }
        for (int r = 0; r < rings; r++) {
            for (int i = 0; i < n; i++) {
                int a = r * (n + 1) + i, b = a + n + 1;
                index(p, a, b, b + 1);
                index(p, a, b + 1, a + 1);
            }
        }
        return p;
    }

    private static void vertex(Part p, float x, float y, float z, float nx, float ny, float nz) {
        p.grow(STRIDE);
        float[] d = p.data;
        int at = p.size;
        d[at] = x;
        d[at + 1] = y;
        d[at + 2] = z;
        d[at + 3] = nx;
        d[at + 4] = ny;
        d[at + 5] = nz;
        d[at + 6] = 0.5f;
        d[at + 7] = 0.5f;
        d[at + 8] = 0.45f;   // (the stand-ins' grey: the harness only shows them)
        d[at + 9] = 0.45f;
        d[at + 10] = 0.45f;
        d[at + 11] = 0f;
        p.size += STRIDE;
    }

    private static void index(Part p, int a, int b, int c) {
        p.growIndex(3);
        p.indices[p.indexCount++] = a;
        p.indices[p.indexCount++] = b;
        p.indices[p.indexCount++] = c;
    }

    private void blur(int from, int toFbo, float stepX, float stepY) {
        glBindFramebuffer(GL_FRAMEBUFFER, toFbo);
        glUseProgram(pBlur.id);
        bindTexture(8, from);
        bindTexture(9, depthTex);
        glUniform1i(pBlur.u("uPicture"), 8);
        glUniform1i(pBlur.u("uDepth"), 9);
        glUniform2f(pBlur.u("uStep"), stepX, stepY);
        if ((lighting & CONTACT) != 0) glUniform1i(pBlur.u("uContact"), from == aoTex || from == aoTex2 ? 1 : 0);
        glUniform1f(pBlur.u("uNear"), NEAR);
        glUniform1f(pBlur.u("uFar"), FAR);
        glBindVertexArray(noMeshVao);
        glDrawArrays(GL_TRIANGLES, 0, 3);
    }

    private static void bindTexture(int unit, int id) {
        glActiveTexture(GL_TEXTURE0 + unit);
        glBindTexture(GL_TEXTURE_2D, id);
    }

    private void bindMultisample(int unit, int id) {
        if(!builtMS){bindTexture(unit,id);return;}
        glActiveTexture(GL_TEXTURE0 + unit);
        glBindTexture(GL_TEXTURE_2D_MULTISAMPLE, id);
    }

    private void unbindMultisample(int unit) {
        if(!builtMS){bindTexture(unit,0);return;}
        glActiveTexture(GL_TEXTURE0 + unit);
        glBindTexture(GL_TEXTURE_2D_MULTISAMPLE, 0);
    }

    private void uniform(int at, Matrix4f m) {
        mat4.clear();
        m.get(mat4);
        glUniformMatrix4fv(at, false, mat4);
    }

    private void uniform3(int at, Matrix3f m) {
        mat3.clear();
        m.get(mat3);
        glUniformMatrix3fv(at, false, mat3);
    }

    private void mark(String name) {
        if (watchFrames > 0) cardOk(name);
        if (!profile || queryCount >= queries.length) return;
        if (queries[queryCount] == 0) queries[queryCount] = glGenQueries();
        glQueryCounter(queries[queryCount], GL_TIMESTAMP);
        queryNames[queryCount++] = name;
    }

    /** What each pass took in the last frame, for tools\barframe (after glFinish). */
    public String profileReport() {
        StringBuilder s = new StringBuilder();
        long last = 0;
        for (int i = 0; i < queryCount; i++) {
            long t = glGetQueryObjecti64(queries[i], GL_QUERY_RESULT);
            if (i > 0) s.append(String.format(java.util.Locale.ROOT, "%s %.2f  ", queryNames[i], (t - last) / 1e6));
            last = t;
        }
        return s.toString();
    }

    // ------------------------------------------------------------- building

    // Only the integrated menu needs a playable first frame while the driver
    // links the studies. Keep the offline path synchronous (16 Dec 2026).
    static int lightPrograms(int light, boolean tune) {
        if ((light & WHITEOUT_VI) != 0) return tune ? WinterCompile.TUNED : WinterCompile.SNOW;
        if ((light & CYCLE) != 0) return WinterCompile.CYCLE;
        if ((light & FOURTH) != 0) return WinterCompile.FOURTH;
        if ((light & THIRD) != 0) return WinterCompile.RAYS;
        return WinterCompile.BASE;
    }

    boolean winterReady(WinterOptions options) {
        if (!glReady) {
            savedDraw = glGetInteger(GL_DRAW_FRAMEBUFFER_BINDING);
            savedRead = glGetInteger(GL_READ_FRAMEBUFFER_BINDING);
            glGetIntegerv(GL_VIEWPORT, savedViewport);
            forgetCardErrors();
            try {
                buildGL();
                cardOk("room materials");
            } finally {
                giveBackFramebuffer();
            }
        }
        if (pending == null) return true;
        boolean first = pending.cold();
        boolean ready = pending.ready(lightPrograms(options.light, options.tuned));
        if (first) {
            if (pending.cold()) lighting = 0;
            else watchFrames = WATCH_FRAMES;
        }
        if (pending.finished()) pending = null;
        if (!ready) return false;
        return true;
    }

    private void buildGL() {
        if (!GL.getCapabilities().OpenGL33) throw new IllegalStateException("OpenGL 3.3 is not there");
        int active = glGetInteger(GL_ACTIVE_TEXTURE);
        int alignment = glGetInteger(GL_UNPACK_ALIGNMENT), rowLength = glGetInteger(GL_UNPACK_ROW_LENGTH);
        int vao = glGetInteger(GL_VERTEX_ARRAY_BINDING);
        int arrayBuffer = glGetInteger(GL_ARRAY_BUFFER_BINDING);
        // 21 Dec 2026, author. The mesh is frozen until all of these
        // CPU-only lists are ready. GL uploads stay on the render thread.
        var surfaces=KnoxBarMesh.prepare(this::prepareStaticT);
        try {
            pRoom = program("room.vert", "room.frag");
            pGlass = program("room.vert", "glass.frag");
            shaderText.put("foldedShadow.vert",foldedSheets(shaderText.get("shadow.vert")));
            pShadow = program("foldedShadow.vert", "shadow.frag");
            pSky = program("quad.vert", "sky.frag");
            pAo = program("quad.vert", "ao.frag");
            pBlur = program("quad.vert", "blur.frag");
            pAir = program("quad.vert", "air.frag");
            pTone = program("quad.vert", "tone.frag");
            pMotes = program("motes.vert", "motes.frag");
            pBloomDown = program("quad.vert", "bloom_down.frag");
            pBloomUp = program("quad.vert", "bloom_up.frag");
            pFinal = program("quad.vert", "final.frag");
            pWalker = program("room.vert", "walker.frag");
            shaderText.put("ember.vert",shaderText.get("ember.vert")
                .replace("0.03;","0.004;").replace("p.y -= DOWN;","")
                .replace("0.35 + 0.65 * uGlow","0.16 + 0.84 * uGlow")
                .replace("18.0 + 16.0 * uGlow","10.0 + 7.0 * uGlow"));
            shaderText.put("ember.frag",shaderText.get("ember.frag")
                .replace("vec3(1.0, 0.42, 0.12)","vec3(1.0, 0.105 + 0.24*vGlow, 0.022 + 0.046*vGlow)"));
            pEmber = program("ember.vert", "ember.frag");
            pBulb = program("bulb.vert", "bulb.frag");
            pSnow = program("snow.vert", "snow.frag");
            pPuff = program("puff.vert", "puff.frag");
            pFocus = program("quad.vert", "focus.frag");
            pDof = program("quad.vert", "dof.frag");
            if (!classic) {
                if (actorMotion != null) pending = new WinterCompile();
                stageInit();
                stormInit();
                rayInit();
                initIV();
                velocityPrograms();
                cycleInit();
            }
            shaderText.clear();
            // The whole-screen passes and the motes make their points from gl_VertexID, yet the
            // game's context is the compatibility one: with no array enabled a draw may draw
            // nothing and say nothing, on AMD and Intel under Mesa (QA, 2026-10-31). The array is
            // there to be enabled, no shader reads it.
            noMeshVao = glGenVertexArrays();
            glBindVertexArray(noMeshVao);
            int points = glGenBuffers();
            allBuffers.add(points);
            glBindBuffer(GL_ARRAY_BUFFER, points);
            glBufferData(GL_ARRAY_BUFFER, MOTES * 4L, GL_STATIC_DRAW);
            glEnableVertexAttribArray(0);
            glVertexAttribPointer(0, 1, GL_FLOAT, false, 0, 0);
            buildPuffs();
            glActiveTexture(GL_TEXTURE0 + 13);
            for (Map.Entry<String, KnoxBarMesh.Picture> e : pictures.entrySet()) {
                if(!classic&&e.getValue().opaque){
                    for(Part part:still)if(e.getKey().equals(part.texture))part.depthSolidT=true;
                }
                textures.put(e.getKey(), upload(e.getValue()));
                e.getValue().free();
            }
            pictures.clear();
            white1 = solid(255);
            if (!classic) buildWireV();
            black1 = solid(0);
            glBindTexture(GL_TEXTURE_2D, 0);
            surfaces.join();
            for (Part p : still) buildPart(p);
            prepareFacesT();
            if (!classic) buildLitterVI();
            Part toy=plush();
            if(!classic&&toy!=null){
                // Keep the real toy random. A seeded route must reproduce
                // the same fine flakes on the fur as well as in the room.
                plushSnow=seed==0?new PlushSnow(toy):new PlushSnow(toy,new java.util.Random(seed));
                moving.add(plushSnow.shell);
            }
            for (Part p : moving) buildPart(p);
            if(plushSnow!=null){plushSnow.shell.textureId=white1;plushSnow.shell.indexCount=0;}
            if (!classic) {
                cordV.mesh.textureId = white1;
            }
            cylinder = unitCylinder();
            sphere = unitSphere();
            buildPart(cylinder);
            buildPart(sphere);
            glReady = true;
        } finally {
            // Let the worker leave the frame before the fallback frees it.
            if(!surfaces.isDone())surfaces.exceptionally(error -> null).join();
            staging.close();
            glActiveTexture(active);
            glPixelStorei(GL_UNPACK_ALIGNMENT, alignment);
            glPixelStorei(GL_UNPACK_ROW_LENGTH, rowLength);
            glBindVertexArray(vao);
            glBindBuffer(GL_ARRAY_BUFFER, arrayBuffer);
        }
    }

    /** A square's corners, and the store each particle's place and look go to, one per square. */
    private void buildPuffs() {
        puffVao = glGenVertexArrays();
        glBindVertexArray(puffVao);
        int corners = glGenBuffers();
        allBuffers.add(corners);
        glBindBuffer(GL_ARRAY_BUFFER, corners);
        glBufferData(GL_ARRAY_BUFFER, new float[] {-1, -1, 1, -1, -1, 1, 1, 1}, GL_STATIC_DRAW);
        glEnableVertexAttribArray(0);
        glVertexAttribPointer(0, 2, GL_FLOAT, false, 0, 0);
        puffVbo = glGenBuffers();
        allBuffers.add(puffVbo);
        glBindBuffer(GL_ARRAY_BUFFER, puffVbo);
        glBufferData(GL_ARRAY_BUFFER, KnoxBarLife.MAX * KnoxBarLife.LOOK * 4L, GL_STREAM_DRAW);
        int stride = KnoxBarLife.LOOK * 4;
        glEnableVertexAttribArray(1);
        glVertexAttribPointer(1, 4, GL_FLOAT, false, stride, 0);
        glVertexAttribDivisor(1, 1);
        glEnableVertexAttribArray(2);
        glVertexAttribPointer(2, 4, GL_FLOAT, false, stride, 4 * 4);
        glVertexAttribDivisor(2, 1);
    }

    private void buildPart(Part p) {
        Integer texture = p.texture == null ? null : textures.get(p.texture);
        p.textureId = texture == null ? 0 : texture;   // (a capsule's mesh has no picture of its own)
        FloatBuffer vertices = staging.floats(p.size);
        vertices.put(p.data, 0, p.size).flip();
        IntBuffer indices = staging.indices(p.indexCount);
        indices.put(p.indices, 0, p.indexCount).flip();
        p.vao = glGenVertexArrays();
        glBindVertexArray(p.vao);
        p.vbo = glGenBuffers();
        p.ibo = glGenBuffers();
        allBuffers.add(p.vbo);
        allBuffers.add(p.ibo);
        glBindBuffer(GL_ARRAY_BUFFER, p.vbo);
        glBufferData(GL_ARRAY_BUFFER, vertices, p.moves >= PLUSH ? GL_DYNAMIC_DRAW : GL_STATIC_DRAW);
        glBindBuffer(GL_ELEMENT_ARRAY_BUFFER, p.ibo);
        glBufferData(GL_ELEMENT_ARRAY_BUFFER, indices, GL_STATIC_DRAW);
        int stride = STRIDE * 4;
        glEnableVertexAttribArray(0);
        glVertexAttribPointer(0, 3, GL_FLOAT, false, stride, 0);
        glEnableVertexAttribArray(1);
        glVertexAttribPointer(1, 3, GL_FLOAT, false, stride, 3 * 4);
        glEnableVertexAttribArray(2);
        glVertexAttribPointer(2, 2, GL_FLOAT, false, stride, 6 * 4);
        glEnableVertexAttribArray(3);
        glVertexAttribPointer(3, 4, GL_FLOAT, false, stride, 8 * 4);
        stagePart(p);
        splitServiceV(p);
        p.surfaceT=surfaceT(p);
        if(p.surfaceT==PLAIN_T&&bySurfaceT[PLAIN_T]==null)p.surfaceT=MIXED_T;
        // Surface classification also excludes the hand-cut eye openings
        // (finish 8). Loose pages substitute a different texture at draw time.
        p.depthSolidT&=p.surfaceT!=0&&p!=copies;
        if(p.moves!=STILL&&p.finish!=null&&!p.glass&&!p.outside&&p.texture!=null){
            p.propT=true;
            for(int j=0;j<p.indexCount;j++)if((p.finish[p.indices[j]]&255)>=20){p.propT=false;break;}
        }
        indexT(p);
        if(p==cordV.mesh)cordExtentT(p);
        if(p.moves==PLUSH){
            FloatBuffer nap=BufferUtils.createFloatBuffer(p.size/STRIDE*4);
            for(int i=0;i<p.size;i+=STRIDE){
                int face=i/(3*STRIDE);
                boolean body=face>=2144&&face<2560;
                boolean head=face<520&&p.data[i+1]>.262f&&p.data[i+2]<.053f;
                boolean snowy=head||face>=1222&&face<1550||face>=2560&&face<3120||face>=3552&&face<4020;
                float up=Math.max(0,p.data[i+4]);
                float weight=body?.38f+.25f*up:snowy?.12f+.88f*up:0;
                nap.put(p.data,i,3).put(weight);
            }
            int id=glGenBuffers();allBuffers.add(id);
            glBindBuffer(GL_ARRAY_BUFFER,id);
            glBufferData(GL_ARRAY_BUFFER,nap.flip(),GL_STATIC_DRAW);
            glEnableVertexAttribArray(6);glVertexAttribPointer(6,4,GL_FLOAT,false,16,0);
            restButtons=p.data;combToy(p);
        }
        glBindVertexArray(0);
        p.data = null;
        p.indices = null;
    }

    private static int upload(KnoxBarMesh.Picture pic) {
        int id = glGenTextures();
        glBindTexture(GL_TEXTURE_2D, id);
        glPixelStorei(GL_UNPACK_ALIGNMENT, 4);
        glPixelStorei(GL_UNPACK_ROW_LENGTH, 0);
        glTexImage2D(GL_TEXTURE_2D, 0, GL_SRGB8_ALPHA8, pic.width, pic.height, 0, GL_RGBA, GL_UNSIGNED_BYTE, pic.pixels);
        glGenerateMipmap(GL_TEXTURE_2D);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR_MIPMAP_LINEAR);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_REPEAT);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_REPEAT);
        if (GL.getCapabilities().GL_EXT_texture_filter_anisotropic)
            glTexParameterf(GL_TEXTURE_2D, 0x84FE, Math.min(16f, glGetFloat(0x84FF)));
        return id;
    }

    private static int solid(int value) {
        int id = glGenTextures();
        glBindTexture(GL_TEXTURE_2D, id);
        IntBuffer one = BufferUtils.createIntBuffer(1);
        one.put(value | value << 8 | value << 16 | 255 << 24).flip();
        glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, 1, 1, 0, GL_RGBA, GL_UNSIGNED_BYTE, one);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
        return id;
    }

    private void bindClock(Program program) {
        if (pending != null) pending.clock(program.id, CYCLE_SLOT);
        else WinterCompile.bind(program.id, CYCLE_SLOT);
    }

    private Program program(String vert, String frag) {
        if (pending != null) {
            Program p = new Program(pending.queue(vert, frag, shaderText.get(vert), shaderText.get(frag)));
            p.vert = vert;
            p.frag = frag;
            return p;
        }
        int v = shader(GL_VERTEX_SHADER, vert), f;
        try {
            f = shader(GL_FRAGMENT_SHADER, frag);
        } catch (RuntimeException e) {
            glDeleteShader(v);
            throw e;
        }
        int id = glCreateProgram();
        glAttachShader(id, v);
        glAttachShader(id, f);
        glLinkProgram(id);
        glDeleteShader(v);
        glDeleteShader(f);
        if (glGetProgrami(id, GL_LINK_STATUS) == GL_FALSE) {
            String log = glGetProgramInfoLog(id);
            glDeleteProgram(id);
            throw new IllegalStateException(vert + " + " + frag + ": " + log);
        }
        Program result=new Program(id); result.vert=vert;result.frag=frag;return result;
    }

    private int shader(int type, String name) {
        int id = glCreateShader(type);
        glShaderSource(id, shaderText.get(name));
        glCompileShader(id);
        if (glGetShaderi(id, GL_COMPILE_STATUS) == GL_FALSE) {
            String log = glGetShaderInfoLog(id);
            glDeleteShader(id);
            throw new IllegalStateException(name + ": " + log);
        }
        return id;
    }

    private void buildTargets(int w, int h, int quality) {
        int active = glGetInteger(GL_ACTIVE_TEXTURE);
        try {
            freeTargets();
            width = w;
            height = h;
            builtQuality = quality;
            // (a card may give fewer for a depth picture than for colours: only 1 is promised - overhaul, 2026-11-04)
            builtMS=neural==null||neural.msaa();
            samples = builtMS && quality == 1 ? Math.max(1, Math.min(4, Math.min(glGetInteger(GL_MAX_COLOR_TEXTURE_SAMPLES),
                glGetInteger(GL_MAX_DEPTH_TEXTURE_SAMPLES)))) : 1;
            glActiveTexture(GL_TEXTURE0 + 13);
            buildTargetsOn(w, h, quality);
            glBindTexture(GL_TEXTURE_2D, 0);
        } finally {
            glActiveTexture(active);
        }
    }

    private void buildTargetsOn(int w, int h, int quality) {
        if(!builtMS){
            hdrColor=target(GL_RGBA16F,w,h,GL_RGBA,GL_FLOAT,GL_NEAREST);
            hdrDepth=target(GL_DEPTH_COMPONENT32F,w,h,GL_DEPTH_COMPONENT,GL_FLOAT,GL_NEAREST);
            hdrFbo=colorFbo(hdrColor);
            glFramebufferTexture2D(GL_FRAMEBUFFER,GL_DEPTH_ATTACHMENT,GL_TEXTURE_2D,hdrDepth,0);
            check("single sample frame");
            if(glGetInteger(GL_SAMPLES)!=0)throw new IllegalStateException("Unexpected raster sample pattern");
        }else{
        hdrColor = glGenTextures();
        glBindTexture(GL_TEXTURE_2D_MULTISAMPLE, hdrColor);
        glTexImage2DMultisample(GL_TEXTURE_2D_MULTISAMPLE, samples, GL_RGBA16F, w, h, true);
        hdrDepth = glGenTextures();
        glBindTexture(GL_TEXTURE_2D_MULTISAMPLE, hdrDepth);
        glTexImage2DMultisample(GL_TEXTURE_2D_MULTISAMPLE, samples, GL_DEPTH_COMPONENT32F, w, h, true);
        glBindTexture(GL_TEXTURE_2D_MULTISAMPLE, 0);
        hdrFbo = glGenFramebuffers();
        glBindFramebuffer(GL_FRAMEBUFFER, hdrFbo);
        glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D_MULTISAMPLE, hdrColor, 0);
        glFramebufferTexture2D(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_TEXTURE_2D_MULTISAMPLE, hdrDepth, 0);
        check("frame");

        }
        pictureTex = target(GL_RGBA16F, w, h, GL_RGBA, GL_FLOAT, GL_LINEAR);
        pictureFbo = colorFbo(pictureTex);
        pickTargetsT(tune(TARGETS)&&!builtMS);
        if(!tune(TARGETS))allocateFocusT();
        for (int i = 0; i < 2; i++) {
            focusTex[i] = target(GL_R32F, 1, 1, GL_RED, GL_FLOAT, GL_NEAREST);
            focusFbo[i] = colorFbo(focusTex[i]);
        }
        focusFresh = true;

        int hw = Math.max(1, w / 2), hh = Math.max(1, h / 2);
        if (quality == 1) {
            aoTex = target(GL_R8, hw, hh, GL_RED, GL_UNSIGNED_BYTE, GL_LINEAR);
            aoFbo = colorFbo(aoTex);
            aoTex2 = target(GL_R8, hw, hh, GL_RED, GL_UNSIGNED_BYTE, GL_LINEAR);
            aoFbo2 = colorFbo(aoTex2);
            airTex = target(GL_RGBA16F, hw, hh, GL_RGBA, GL_FLOAT, GL_LINEAR);
            airFbo = colorFbo(airTex);
            airTex2 = target(GL_RGBA16F, hw, hh, GL_RGBA, GL_FLOAT, GL_LINEAR);
            airFbo2 = colorFbo(airTex2);
        }
        int bw = w, bh = h;
        for (int i = 0; i < BLOOM_STEPS; i++) {
            bw = Math.max(1, bw / 2);
            bh = Math.max(1, bh / 2);
            bloomW[i] = bw;
            bloomH[i] = bh;
            bloomTex[i] = target(GL_R11F_G11F_B10F, bw, bh, GL_RGB, GL_FLOAT, GL_LINEAR);
            bloomFbo[i] = colorFbo(bloomTex[i]);
        }
        buildShadow(quality == 1 ? 4096 : 2048);
    }

    private void buildShadow(int w) {
        // the light's own axes
        Vector3f x = new Vector3f(1, 0, 0).sub(new Vector3f(DIR).mul(DIR.x)).normalize();
        Vector3f y = new Vector3f(x).cross(DIR).normalize();
        if (y.y < 0) y.negate();
        // the openings' corners seen from the light: nothing else can get light
        float[][] corners = {{-2.2f, 0f}, {-2.2f, 2.5f}, {4.4f, 0f}, {4.4f, 2.5f}};
        float minX = Float.MAX_VALUE, maxX = -Float.MAX_VALUE, minY = Float.MAX_VALUE, maxY = -Float.MAX_VALUE;
        float minD = Float.MAX_VALUE, maxD = -Float.MAX_VALUE;
        Vector3f c = new Vector3f();
        for (float[] k : corners) {
            c.set(k[0] * U, k[1] * U, WALL_Z);
            minX = Math.min(minX, c.dot(x));
            maxX = Math.max(maxX, c.dot(x));
            minY = Math.min(minY, c.dot(y));
            maxY = Math.max(maxY, c.dot(y));
            minD = Math.min(minD, c.dot(DIR));
            maxD = Math.max(maxD, c.dot(DIR));
        }
        float margin = 0.35f;
        minX -= margin;
        maxX += margin;
        minY -= margin;
        maxY += margin;
        // what stands out in the snow casts too; down to the floor where the highest ray lands
        minD -= 1.6f;
        maxD += 2.8f * U / -DIR.y;
        float sizeX = maxX - minX, sizeY = maxY - minY;
        shadowDepthRange = maxD - minD;
        shadowUvX = 1f / sizeX;
        shadowUvY = 1f / sizeY;
        shadowW = w;
        shadowH = Math.max(256, Math.round(w * sizeY / sizeX));
        // world to the map's -1..1
        lightMatrix.set(
            x.x * 2 / sizeX, y.x * 2 / sizeY, DIR.x * 2 / shadowDepthRange, 0,
            x.y * 2 / sizeX, y.y * 2 / sizeY, DIR.y * 2 / shadowDepthRange, 0,
            x.z * 2 / sizeX, y.z * 2 / sizeY, DIR.z * 2 / shadowDepthRange, 0,
            -(minX + maxX) / sizeX, -(minY + maxY) / sizeY, -(minD + maxD) / shadowDepthRange, 1);
        rememberSunV();
        shadowStatic = target(GL_DEPTH_COMPONENT32F, shadowW, shadowH, GL_DEPTH_COMPONENT, GL_FLOAT, GL_NEAREST);
        shadowNow = target(GL_DEPTH_COMPONENT32F, shadowW, shadowH, GL_DEPTH_COMPONENT, GL_FLOAT, GL_NEAREST);
        shadowStaticFbo = depthOnlyFbo(shadowStatic);
        shadowNowFbo = depthOnlyFbo(shadowNow);
        shadowBuilt = false;
    }

    private static int target(int format, int w, int h, int pixelFormat, int pixelType, int filter) {
        int id = glGenTextures();
        glBindTexture(GL_TEXTURE_2D, id);
        glTexImage2D(GL_TEXTURE_2D, 0, format, w, h, 0, pixelFormat, pixelType, (java.nio.ByteBuffer) null);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, filter);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, filter);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
        return id;
    }

    private static int colorFbo(int texture) {
        int fbo = glGenFramebuffers();
        glBindFramebuffer(GL_FRAMEBUFFER, fbo);
        glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, texture, 0);
        check("colour");
        return fbo;
    }

    private static int depthOnlyFbo(int texture) {
        int fbo = glGenFramebuffers();
        glBindFramebuffer(GL_FRAMEBUFFER, fbo);
        glFramebufferTexture2D(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_TEXTURE_2D, texture, 0);
        glDrawBuffer(GL_NONE);
        glReadBuffer(GL_NONE);
        check("shadow");
        return fbo;
    }

    private static void check(String what) {
        int status = glCheckFramebufferStatus(GL_FRAMEBUFFER);
        if (status != GL_FRAMEBUFFER_COMPLETE) throw new IllegalStateException(what + " framebuffer: " + status);
    }

    private void freeTargets() {
        clearTargetsT();
        dropVI();
        freeVelocity();
        resetIV();
        dropHistory();
        int[] fbos = {hdrFbo, depthFbo, pictureFbo, aoFbo, aoFbo2, airFbo, airFbo2, shadowStaticFbo, shadowNowFbo, dofFbo,
            focusFbo[0], focusFbo[1]};
        for (int f : fbos) if (f != 0) glDeleteFramebuffers(f);
        int[] texs = {hdrColor, hdrDepth, depthTex, pictureTex, aoTex, aoTex2, airTex, airTex2, shadowStatic, shadowNow, dofTex,
            focusTex[0], focusTex[1]};
        for (int t : texs) if (t != 0) glDeleteTextures(t);
        hdrFbo = depthFbo = pictureFbo = aoFbo = aoFbo2 = airFbo = airFbo2 = shadowStaticFbo = shadowNowFbo = dofFbo = 0;
        hdrColor = hdrDepth = depthTex = pictureTex = aoTex = aoTex2 = airTex = airTex2 = shadowStatic = shadowNow = dofTex = 0;
        focusFbo[0] = focusFbo[1] = focusTex[0] = focusTex[1] = 0;
        for (int i = 0; i < BLOOM_STEPS; i++) {
            if (bloomFbo[i] != 0) glDeleteFramebuffers(bloomFbo[i]);
            if (bloomTex[i] != 0) glDeleteTextures(bloomTex[i]);
            bloomFbo[i] = bloomTex[i] = 0;
        }
        width = height = 0;
    }

    /** Everything from the card (render thread). The menu is gone: 4K at 4 samples is a lot. */
    public void release() {
        if (released) return;
        released = true;
        if (began) {
            began = false;
            giveBackColorMask();
            giveBackFramebuffer();
        }
        for (KnoxBarMesh.Picture p : pictures.values()) p.free();
        pictures.clear();
        shaderText.clear();
        glReady = false;
        if (pending != null) pending.cancel();
        pending = null;
        freeTargets();
        freePhotos();
        cycleRelease();
        freeMotionPrograms();
        releaseIV();
        rayRelease();
        stormRelease();
        stageRelease();
        Program[] all = {pRoom, pGlass, pShadow, pSky, pAo, pBlur, pAir, pTone, pMotes, pBloomDown, pBloomUp, pFinal, pWalker, pEmber, pBulb, pSnow, pPuff, pFocus, pDof};
        for (Program p : all) if (p != null) glDeleteProgram(p.id);
        for (int id : textures.values()) glDeleteTextures(id);
        textures.clear();
        for (int id : allBuffers) glDeleteBuffers(id);
        allBuffers.clear();
        for (Part p : still) glDeleteVertexArrays(p.vao);
        for (Part p : moving) glDeleteVertexArrays(p.vao);
        for (Part p : new Part[] {cylinder, sphere}) if (p != null && p.vao != 0) glDeleteVertexArrays(p.vao);
        cylinder = sphere = null;
        if (noMeshVao != 0) glDeleteVertexArrays(noMeshVao);
        if (puffVao != 0) glDeleteVertexArrays(puffVao);
        puffVao = puffVbo = 0;
        if (white1 != 0) glDeleteTextures(white1);
        if (black1 != 0) glDeleteTextures(black1);
        noMeshVao = white1 = black1 = 0;
        for (int id : queries) if (id != 0) glDeleteQueries(id);
    }
    // 16 Dec. The original lighting and passes I through VI share the room and scene buffers.
    private static final int CONTACT=1, SKYMAP=2, BOUNCE=4, LOCAL=8, FINISH=16, AIR=32;
    private static final int LAMPS=25, FACE=192, OIL=512, MAP_W=18*FACE, MAP_H=OIL+8*FACE;
    private static final int CONTACT_W=3072, CONTACT_H=2816;
    private static final float OIL_RANGE=5.65f, STRING_RANGE=3.85f;
    private int lighting;
    public void lighting(int mask) { lighting=classic ? 0 : mask&FULL_VI; }

    private Program savedRoom, savedGlass, savedAo, savedBlur, savedAir, savedMotes, savedFinal;
    private Program newRoom, newGlass, newAo, newBlur, newAir, newMotes, newFinal, footprint;
    private int contactField, contactFbo, pointComparison;
    private static final String zMode="auto";
    private Program zRoom;
    private int roomField, closeField, pointDepth, pointFbo, touchDepth, touchFbo, sillDepth, sillFbo;
    WinterLight actorLighting;
    private final float[] positions=new float[LAMPS*4], radiance=new float[LAMPS*3];
    private final FloatBuffer pointBuffer=BufferUtils.createFloatBuffer(LAMPS*4);
    private final FloatBuffer powerBuffer=BufferUtils.createFloatBuffer(LAMPS*3);
    private final Matrix4f depthMatrix=new Matrix4f(), spillA=new Matrix4f(), spillB=new Matrix4f();
    private final Vector3f objectCenter=new Vector3f();
    private int lightsActive;
    private static final boolean AUDIT=false;

    // Each face keeps a finish, even in the large parts that combine many props.
    // 1 wood, 2 steel, 3 brass, 4 enamel, 5 glass, 6 paper, 7 fibre, 8 fur,
    // 9 lamp glass, 10 snow, 11 cloth, 12 counter, 13 dark iron, 14 light bulb.
    private static byte surfaceFinish(String m,String t,float u,float v,float x,float y,float z,int vertex){
        int i=(int)(u*8)+8*(int)(v*8);
        if(m.endsWith(".HolidayFir")){
            if(i==16||i==17)return 1; // wooden stand
            if(i>=19&&i<32)return 4;  // foil and old silvered glass
            if(i>=32&&i<40)return 6;  // wrapping paper
            if(i>=40&&i<48)return 11; // ribbon
            return 0;
        }
        if(m.endsWith(".Journal"))return (byte)(v>.03f?6:switch((int)(64*u)){case 2->3;case 13,17,43->11;case 22->13;default->6;});
        if(t.contains("bar_study")){
            if(m.endsWith(".Pencil"))return (byte)(i==6||i==9?2:i==27?4:1);
            if(v>=.5f)return 6;
            return (byte)(i==7||i==8?3:i==27||i==2?4:5);
        }
        if(t.contains("bar_ge.")){
            if(v>=.75f)return (byte)(u<.5f?13:6);
            // 20 Dec, author. Only the six dial vertices get the flat cover glass.
            if(m.endsWith(".Radio")&&u>=.5f&&v>=.25f&&v<.4844f)return 16;
            if(v>=.25f)return (byte)(u<.5f?13:v<.4844f?5:4);
            return (byte)(i==12?3:i==15?11:i==2||i==3||i==13?4:i==0||i==1?13:2);
        }
        if(t.contains("bar_aid")){
            if(v<.25f)return (byte)(switch(i){case 3,4,5,14->2;case 8,9,15->5;case 10,11,12->7;default->4;});
            if(v>=.836f)return 7;
            if(u<.5f)return (byte)(v<.375f?4:6);
            return (byte)(v>=.53125f?4:u>=.75f&&v<.375f?6:7);
        }
        if(t.contains("bar_joinery")){
            int a=(int)(v*2048/84);
            if(a==14||a==15)return 3;
            if(a==12||a==21||a==23)return 13;
            if(a==13)return 2;
            // The second eight-sided seat in furniture15 is upholstered, including its edge.
            if(m.contains(".Chair")&&vertex>=2388&&vertex<2580)return 11;
            if(m.endsWith(".Stool")&&(a==6||a==7||a==8||a==20))return 11;
            return 1;
        }
        if(t.contains("bar_fittings")){
            int b=(int)(v*4096);
            if(b<1152)return (byte)(u<.5f?4:6);
            if(b<2176)return 1;
            if(b<2560){
                int a=(b-2176)/128*32+(int)(u*32);
                if(a==58)return 9;
                if(m.endsWith(".Service")&&x*1.22f>2.51f&&x*1.22f<2.8f&&z*1.22f>.55f&&z*1.22f<.88f&&y*1.22f>1.10f)return 5;
                if(a==2||a==42)return 3;
                if(a==5||a==3||a==19||a==47||a==76||a==77||a==63)return 2;
                if(a==4||a==14||a==15||a==81||a==85||a==87)return 13;
                if(a==6||a==7||a==8||a==10||a==46||a==59||a==60||a==65||a==68||a==69)return 5;
                if(a==11||a==51||a==83)return 6;
                if(a==12||a==21||a==48||a==61)return 11;
                if(a==0||a==1||a==16||a==17||a==50||a==62||a==64)return 1;
                return 4;
            }
            if(b<2912)return 6;
            if(u<.5625f&&b>=3552)return 11;
            if(u<.125f||u>=.71875f&&b<3296)return 6;
            if(u<.71875f)return 4;
            if(u>.857f)return 11;
            return (byte)(b<3530||b>=3712?6:5);
        }
        if(t.contains("bar_stage")){
            if(m.endsWith(".GarlandBulbs"))return 14;
            if(m.endsWith(".WindowGlass"))return 5;
            if(m.contains(".Sheet")||m.contains(".Notice")||m.endsWith(".Missing")||m.endsWith(".Tally"))return 6;
            int a=(int)(v*2048/26);
            if(u*3328<2048){
                if(m.endsWith(".Sides")&&y*1.22f<1.0f)return 1;
                if(m.endsWith(".WallThings"))return 11;
                if(m.endsWith(".EmptyCrates")&&v>.25f&&v<.31f)return 4;
                return 6;
            }
            if(v*2048>=1480)return (byte)(m.endsWith(".Jukebox")&&v*2048>1810&&u*3328>2512?4:6);
            if(m.endsWith(".Boards")||m.endsWith(".Fan")&&a!=2)return 1;
            if(m.endsWith(".Sides")){
                float p=x*1.22f,h=y*1.22f,q=z*1.22f;
                if(p>5.4&&q< -4.15&&h>1.1&&h<2.01)return (byte)(a==2?3:11);
                if(p>5.4&&q> -3.64&&q< -1.65&&h<.95)return 2;
                if(p>5.4&&q>.68&&q<1.47&&h>1.1&&h<2.1)return (byte)(a==4||a==22?13:2);
            }
            if(m.endsWith(".Trash")||m.endsWith(".SmokerThings")){
                if(a==6||a==33||a==42||a==50||a==10)return 5;
            }
            if(m.endsWith(".Fire"))return (byte)(a==4||a==15||a==54||a==14?13:a==5?2:a==21||a==52?4:a==3?2:0);
            if(m.endsWith(".Lamp"))return (byte)(a==2?3:a==12||a==9||a==27?5:4);
            if(m.endsWith(".Clock"))return (byte)(a==2?3:13);
            if(m.endsWith(".Rafters"))return (byte)(a==2?3:a==1||a==16?1:2);
            return (byte)(switch(a){
                case 0,1,7,16,17,24,26,37,39 -> 1;
                case 2,44 -> 3;
                case 3,5,19,52,53 -> 2;
                case 4,14,15,22,54 -> 13;
                case 11,23 -> 6;
                case 45,46,47,48 -> 11;
                case 50 -> 5;
                default -> 4;
            });
        }
        if(t.contains("bar_sides_art"))return (byte)(v>.25f&&v<.49f&&u>.378f&&u<.498f?1:m.endsWith(".SidesArt")&&x>0&&z<0?4:6);
        if(t.contains("bar_album"))return 6;
        if(t.contains("bar_rations"))return (byte)(u<.5f?11:v<.25f||u>.75f?6:2);
        if(t.contains("bar_buck"))return (byte)(u>.7f?1:0);
        return finish(m,t,u,v);
    }
    private static byte finish(String model,String texture,float u,float v) {
        if(model.endsWith(".Raccoon"))return 8;
        if(model.endsWith(".CounterTop"))return 12;
        if(model.endsWith(".Aid")){
            if(v*1024>=960)return switch((int)(16*u)){
                case 0,1,2,14,15 -> 4;
                case 3,4 -> 2;
                case 5,7 -> 13;
                case 8,9 -> 5;
                case 11,12,13 -> 7;
                default -> 0;
            };
            if(v*1024>=710)return 7;
            if(v*1024<=192||v*1024>550&&u>.30&&u<.62)return 4;
            if(v*1024>550&&u>.62)return 2;
            return 6;
        }
        if(model.endsWith(".GarlandBulbs"))return 14;
        if(model.endsWith(".JournalPage")||model.endsWith(".SheetNews")||model.endsWith(".SheetMissing"))return 6;
        if(model.endsWith(".Drift"))return 10;
        if(model.endsWith(".WindowGlass"))return 5;
        if(texture.contains("bar_atlas")){
            int x=(int)(u*2048),y=(int)(v*2048);
            if(y>=1024)y=2047-y;
            if(y<64 && ((x>=0&&x<768)||(x>=1024&&x<1536))){
                int mat=x>=1024?48+(x-1024)/32:x/32+24*(y/32);
                return switch(mat){
                    case 0,1,16,17,26 -> 1;
                    case 2,45,58 -> 3;
                    case 3,5,19,63 -> 2;
                    case 4,38,33 -> 13;
                    case 18,27,40,43,59,60,61 -> 4;
                    case 6,7,8,10,35,36,41 -> 5;
                    case 11,42 -> 6;
                    case 12,21,24,37 -> 11;
                    case 20 -> 10;
                    case 34 -> 9;
                    default -> 0;
                };
            }
            if(model.endsWith(".Journal")||model.endsWith(".MapThings")||model.endsWith(".Tally"))return 6;
            if(model.endsWith(".Pencil"))return 4;
            if(model.endsWith(".Whiskey"))return 6;
            if(model.endsWith(".Radio"))return 13;
        }
        if(texture.contains("bar_wall")||texture.contains("bar_floor")||texture.contains("planks")||
           texture.contains("bar_dark")||texture.contains("bar_varnish")||texture.contains("bar_ceiling")||
           model.startsWith("KnoxMenuBarVp."))return 1;
        if(texture.contains("runner"))return 11;
        return 0;
    }

    private String shaderFile(String name) throws IOException {
        return winterFiles.text("light",name);
    }

    private void stageInit() {
        savedRoom=pRoom; savedGlass=pGlass; savedAo=pAo; savedBlur=pBlur; savedAir=pAir; savedMotes=pMotes; savedFinal=pFinal;
        try{
            String hdr=shaderText.get("room.frag");
            String head=hdr.substring(0,hdr.indexOf("void main()"));
            String main=hdr.substring(hdr.indexOf("void main()"),hdr.indexOf("// Reflected sky on the two returns"));
            // Exterior sill fronts in BarWinter end exactly at the inside face of the
            // back wall. Recess just that coplanar edge in both new depth and colour passes.
            shaderText.put("surface.vert",shaderText.get("room.vert").replace("out vec3 vWorld;",
                "uniform bool uYard;\nlayout(location=4) in float aFinish;\nflat out int vFinish;\nout vec3 vWorld;")
                .replace("vWorld = w.xyz;", "if (uYard && abs(w.z*1.22+8.)<.0004 && abs(abs(w.y*1.22-.80)-.0475)<.0004)"
                    + " w.z-=.003/1.22;\n vFinish = int(aFinish); vWorld = w.xyz;"));
            String local=shaderFile("lights.glsl");
            shaderText.put("surface.frag",head+local+shaderFile("surface.glsl")+main+shaderFile("lighting.glsl"));
            shaderText.put("panes.frag", shaderFile("panes.frag").replace("// @lights",local));
            shaderText.put("contact.frag",shaderFile("contact.frag"));
            shaderText.put("footprint.frag",shaderFile("footprint.frag"));
            footprint=program("quad.vert","footprint.frag");
            shaderText.put("filter.frag",shaderFile("filter.frag").replace("fragColor=sum/w;", "fragColor=sum/w; if(!uContact)fragColor.a=texelFetch(uPicture,ivec2(gl_FragCoord.xy),0).a;"));
            String air=shaderText.get("air.frag");
            shaderText.put("mist.frag",air.substring(0,air.indexOf("void main()"))+local+shaderFile("mist.glsl"));
            String specks=shaderText.get("motes.vert");
            shaderText.put("dust.vert",specks.substring(0,specks.indexOf("void main()"))+local+shaderFile("dust.glsl"));
            shaderText.put("dust.frag",shaderFile("dust.frag"));
            shaderText.put("grade.frag",shaderFile("grade.frag"));
            newRoom=program("surface.vert","surface.frag");
            zRoom=program("surface.vert","shadow.frag");
            newGlass=program("room.vert","panes.frag");
            newAo=program("quad.vert","contact.frag");
            newBlur=program("quad.vert","filter.frag");
            newAir=program("quad.vert","mist.frag");
            newMotes=program("dust.vert","dust.frag");
            newFinal=program("quad.vert","grade.frag");
            glActiveTexture(GL_TEXTURE0+1);
            glPixelStorei(GL_UNPACK_ALIGNMENT,1);
            glPixelStorei(GL_UNPACK_ROW_LENGTH,0);
            roomField=field("room",61,16,63);
            closeField=field("counter",140,24,54);
            pointDepth=target(GL_DEPTH_COMPONENT32F,MAP_W,MAP_H,GL_DEPTH_COMPONENT,GL_FLOAT,GL_NEAREST);
            pointFbo=depthOnlyFbo(pointDepth);
            pointComparison=glGenSamplers();
            glSamplerParameteri(pointComparison,GL_TEXTURE_MAG_FILTER,GL_LINEAR);
            glSamplerParameteri(pointComparison,GL_TEXTURE_MIN_FILTER,GL_LINEAR);
            glSamplerParameteri(pointComparison,GL_TEXTURE_COMPARE_MODE,GL_COMPARE_REF_TO_TEXTURE);
            glSamplerParameteri(pointComparison,GL_TEXTURE_COMPARE_FUNC,GL_LEQUAL);
            touchDepth=target(GL_DEPTH_COMPONENT32F,CONTACT_W,CONTACT_H,GL_DEPTH_COMPONENT,GL_FLOAT,GL_NEAREST);
            touchFbo=depthOnlyFbo(touchDepth);
            contactField=target(GL_RGBA8,CONTACT_W,CONTACT_H,GL_RGBA,GL_UNSIGNED_BYTE,GL_LINEAR);
            glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MIN_FILTER,GL_LINEAR_MIPMAP_LINEAR);
            glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MAX_LEVEL,6);
            contactFbo=colorFbo(contactField);
            sillDepth=target(GL_DEPTH_COMPONENT32F,4096,1024,GL_DEPTH_COMPONENT,GL_FLOAT,GL_NEAREST);
            sillFbo=depthOnlyFbo(sillDepth);
            // The higher, diffuse part of the window behind the two oblique shadow views.
            spillMatrix(spillA,-1.30f,2.329f,-8.07f,-2.62f,1.08f,1.02f);
            spillMatrix(spillB,1.14f,2.26f,-8.08f,-.41f,1.12f,1.00f);
        }catch(IOException e){throw new IllegalStateException("Winter lighting: "+e,e);}
    }

    private void spillMatrix(Matrix4f dest,float x,float y,float z,float tx,float ty,float tz){
        dest.setPerspective((float)Math.toRadians(46),2,.035f*U,17f*U)
            .lookAt(x*U,y*U,z*U,tx*U,ty*U,tz*U,0,1,0);
    }

    private void selectStage(int mask) {
        pRoom=mask!=0?newRoom:savedRoom;
        pGlass=(mask&FINISH)!=0?newGlass:savedGlass;
        pAo=(mask&CONTACT)!=0?newAo:savedAo;
        pBlur=(mask&CONTACT)!=0?newBlur:savedBlur;
        pAir=(mask&AIR)!=0?newAir:savedAir;
        pMotes=(mask&AIR)!=0?newMotes:savedMotes;
        pFinal=(mask&AIR)!=0?newFinal:savedFinal;
    }

    // Author, 21 Dec. Both studies use their exact RGBA16F payload.
    // The blend with the secondary light field now happens in bake.py.
    private int field(String name,int w,int h,int d) throws IOException {
        ByteBuffer data=readField(name,w*h*d*6*8);
        int id=glGenTextures();
        glBindTexture(GL_TEXTURE_3D,id);
        glTexImage3D(GL_TEXTURE_3D,0,GL_RGBA16F,w,h,d*6,0,GL_RGBA,GL_HALF_FLOAT,data);
        glTexParameteri(GL_TEXTURE_3D,GL_TEXTURE_MAG_FILTER,GL_LINEAR);
        glTexParameteri(GL_TEXTURE_3D,GL_TEXTURE_MIN_FILTER,GL_LINEAR);
        glTexParameteri(GL_TEXTURE_3D,GL_TEXTURE_WRAP_S,GL_CLAMP_TO_EDGE);
        glTexParameteri(GL_TEXTURE_3D,GL_TEXTURE_WRAP_T,GL_CLAMP_TO_EDGE);
        glTexParameteri(GL_TEXTURE_3D,GL_TEXTURE_WRAP_R,GL_CLAMP_TO_EDGE);
        glBindTexture(GL_TEXTURE_3D,0);
        return id;
    }

    private void stageRelease(){
        if(savedRoom!=null)selectStage(0);
        for(Program p:new Program[]{newRoom,newGlass,newAo,newBlur,newAir,newMotes,newFinal,footprint,zRoom})if(p!=null)glDeleteProgram(p.id);
        if(pointComparison!=0)glDeleteSamplers(pointComparison);
        for(int tex:new int[]{roomField,closeField,pointDepth,touchDepth,sillDepth,contactField})if(tex!=0)glDeleteTextures(tex);
        for(int fbo:new int[]{pointFbo,touchFbo,sillFbo,contactFbo})if(fbo!=0)glDeleteFramebuffers(fbo);
    }

    static boolean intersects(float x,float y,float z,float r,float range,int face) {
        float a=Math.max(0,Math.abs(x)-r), b=Math.max(0,Math.abs(y)-r), c=Math.max(0,Math.abs(z)-r);
        if(a*a+b*b+c*c>range*range)return false;
        float major=(face<2?x:face<4?y:z)*((face&1)==0?1:-1)+r;
        return major>=0 && (face<2?Math.max(b,c):face<4?Math.max(a,c):Math.max(a,b))<=major;
    }

    private static final class FaceListsT {
        int[] varnish, legacy, wide;
        ByteBuffer packed;
    }

    private void prepareStaticT(){
        int[] scratch=null;
        for(Part p:still){
            snowVI.map.include(p);
            if(boundsT(p)&&p.moves==STILL&&p.finish!=null)scratch=facesT(p,scratch);
        }
        snowVI.map.finish(actorMotion!=null);
    }

    // 21 Dec 2026, author. Consecutive triangles often share a whole
    // board or chair. Classify them together for each light's cube face.
    // A group near a plane keeps the exact previous per-triangle test.
    static final int SHADOW_BATCH = 32;
    static float[] rangesT(Part p,float[] box){
        int n=p.indexCount/3;
        float[] groups=new float[4*((n+SHADOW_BATCH-1)/SHADOW_BATCH)];
        for(int i=0,k=0;i<n;i+=SHADOW_BATCH,k+=4){
            float x=box[i*4],y=box[i*4+1],z=box[i*4+2],X=x,Y=y,Z=z,r=0;
            boolean hole=false;
            for(int j=i,end=Math.min(n,i+SHADOW_BATCH);j<end;j++){
                int b=j*4;
                x=Math.min(box[b],x); X=Math.max(box[b],X);
                y=Math.min(box[b+1],y); Y=Math.max(box[b+1],Y);
                z=Math.min(box[b+2],z); Z=Math.max(box[b+2],Z);
                r=Math.max(r,box[b+3]);
                if(p.finish[p.indices[j*3]]==9)hole=true;
            }
            groups[k]=.5f*(x+X);groups[k+1]=.5f*(y+Y);groups[k+2]=.5f*(z+Z);
            // Negative radii still reject outside groups; never copy a hole.
            float scale=Math.max(Math.abs(x)+Math.abs(X),Math.max(Math.abs(y)+Math.abs(Y),Math.abs(z)+Math.abs(Z)));
            float radius=.5f*Math.max(X-x,Math.max(Y-y,Z-z))+r+.00001f*(1+scale+r);
            groups[k+3]=hole?-radius:radius;
        }
        return groups;
    }
    static boolean coversT(float x,float y,float z,float r,float range,int face){
        float a=Math.abs(x)+r,b=Math.abs(y)+r,c=Math.abs(z)+r;
        if(a*a+b*b+c*c>range*range)return false;
        float major=(face<2?x:face<4?y:z)*((face&1)==0?1:-1)-r;
        return major>=(face<2?Math.max(b,c):face<4?Math.max(a,c):Math.max(a,b));
    }

    private void stagePart(Part p){
        if(p.finish!=null){
            var values=staging.take(0,p.size/STRIDE);
            values.put(p.finish,0,p.size/STRIDE).flip();
            int id=glGenBuffers();allBuffers.add(id);
            glBindBuffer(GL_ARRAY_BUFFER,id);
            glBufferData(GL_ARRAY_BUFFER,values,GL_STATIC_DRAW);
            glEnableVertexAttribArray(4);glVertexAttribPointer(4,1,GL_UNSIGNED_BYTE,false,1,0);
        }
        if(p.moves!=STILL)boundsT(p);
        FaceListsT ready=p.uploadT;
        if(ready==null)return;
        p.uploadT=null;
        p.varnishIndex=elementT(ready.varnish);
        if(ready.packed!=null){
            ByteBuffer data=ready.packed;
            int id=glGenBuffers();allBuffers.add(id);
            glBindBuffer(GL_ELEMENT_ARRAY_BUFFER,id);
            glBufferData(GL_ELEMENT_ARRAY_BUFFER,staging.take(0,data.remaining()).put(data).flip(),GL_STATIC_DRAW);
            p.indexV=p.limitV[LAMPS*6]==0?0:id;
            p.pointsIndex=p.limit[LAMPS*6]==0?0:id;
        }else{
            p.indexV=elementT(ready.legacy);
            p.pointsIndex=elementT(ready.wide);
        }
        glBindBuffer(GL_ELEMENT_ARRAY_BUFFER,p.ibo);
        swapFacesV(p);
    }

    private int elementT(int[] data){
        if(data==null||data.length==0)return 0;
        int id=glGenBuffers();allBuffers.add(id);
        glBindBuffer(GL_ELEMENT_ARRAY_BUFFER,id);
        glBufferData(GL_ELEMENT_ARRAY_BUFFER,staging.indices(data.length).put(data).flip(),GL_STATIC_DRAW);
        return id;
    }

    private static boolean boundsT(Part p){
        if(p.texture==null||p.glass||p.outside||p.size==0)return false;
        float[] v=p.data;
        Vector3f lo=new Vector3f(1e6f), hi=new Vector3f(-1e6f), a=new Vector3f();
        for(int i=0;i<p.size;i+=STRIDE){
            a.set(v[i],v[i+1],v[i+2]);lo.min(a);hi.max(a);
        }
        p.bounds.set(lo).add(hi).mul(.5f);
        p.extent=lo.distance(hi)*.5f;
        if(AUDIT)System.out.printf(java.util.Locale.ROOT,"%s (%d) %d tris [%.4f, %.4f, %.4f] [%.4f, %.4f, %.4f]%n",
            p.texture,p.moves,p.indexCount/3,lo.x/U,lo.y/U,lo.z/U,hi.x/U,hi.y/U,hi.z/U);
        return true;
    }

    private int[] facesT(Part p,int[] scratch){
        p.uploadT=new FaceListsT();
        float[] v=p.data;
        Vector3f lo=new Vector3f(),hi=new Vector3f(),a=new Vector3f();
        // Pre-sort the existing index buffer by illuminated volume and cube face.
        // Leave room for the motion of the cable. A long plank can appear on several faces.
        int[] index=scratch;
        if(index==null||index.length<p.indexCount)index=new int[Math.max(300,p.indexCount)];
        int used=0;
        float[] box=new float[p.indexCount/3*4];
        int onBar=0;
        for(int i=0,j=0;i<p.indexCount;i+=3,j+=4){
            lo.set(1e6f);hi.set(-1e6f);
            for(int k=0;k<3;k++){
                int pos=p.indices[i+k]*STRIDE;
                a.set(v[pos],v[pos+1],v[pos+2]);lo.min(a);hi.max(a);
            }
            box[j]=(lo.x+hi.x)*.5f;box[j+1]=(lo.y+hi.y)*.5f;box[j+2]=(lo.z+hi.z)*.5f;
            box[j+3]=.5f*Math.max(hi.x-lo.x,Math.max(hi.y-lo.y,hi.z-lo.z));
            if(hi.y>=1.103f*U&&lo.y<=2.181f*U&&hi.z>=.219f*U&&lo.z<=1.491f*U&&hi.x>=-4.401f*U&&lo.x<=4.401f*U){
                index[onBar++]=p.indices[i];index[onBar++]=p.indices[i+1];index[onBar++]=p.indices[i+2];
            }
        }
        if(AUDIT)System.out.println("Varnish "+onBar/3+" of "+p.indexCount/3);
        if(onBar>0){
            p.varnishCount=onBar;
            p.uploadT.varnish=Arrays.copyOf(index,onBar);
        }
        float[] groups=rangesT(p,box);
        boolean compressT=tuned&&(tuneMask&TARGETS)!=0;
        int[] legacyT=null;
        for(int version=0;version<=1;version++){
            used=0;
            if(version==1){p.limitV=p.limit;p.limit=new int[LAMPS*6+1];}
            for(int slot=1;slot<LAMPS;slot++){
                int b=(slot-1)*3;
                float x=BULB_REST[b],y=BULB_REST[b+1],z=BULB_REST[b+2];
                float reach=(version==1?REACH_V:STRING_RANGE)*U;
                float margin=(slot>=21?.42f:version==1?.26f:.15f)*U;
                for(int f=0;f<6;f++){
                    if(intersects(p.bounds.x-x*U,p.bounds.y-y*U,p.bounds.z-z*U,p.extent+margin,reach,f)){
                        for(int k=0,from=0;k<groups.length;k+=4,from+=SHADOW_BATCH*3){
                            float X=groups[k]-x*U,Y=groups[k+1]-y*U,Z=groups[k+2]-z*U;
                            float r=groups[k+3];
                            if(!intersects(X,Y,Z,Math.abs(r)+margin,reach,f))continue;
                            int end=Math.min(p.indexCount,from+SHADOW_BATCH*3);
                            if(used+end-from>index.length)index=Arrays.copyOf(index,index.length*2);
                            if(r>=0&&coversT(X,Y,Z,r,reach,f)){
                                System.arraycopy(p.indices,from,index,used,end-from);
                                used+=end-from;
                                continue;
                            }
                            for(int i=from,j=from/3*4;i<end;i+=3,j+=4){
                                if(p.finish[p.indices[i]]==9)continue;
                                if(!intersects(box[j]-x*U,box[j+1]-y*U,box[j+2]-z*U,box[j+3]+margin,reach,f))continue;
                                index[used++]=p.indices[i];index[used++]=p.indices[i+1];index[used++]=p.indices[i+2];
                            }
                        }
                    }
                    p.limit[slot*6+f+1]=used;
                }
            }
            if(version==0)legacyT=Arrays.copyOf(index,used);
            else if(compressT)packFacesT(p,legacyT,index,used);
            else{
                p.uploadT.legacy=legacyT;
                p.uploadT.wide=Arrays.copyOf(index,used);
            }
        }
        return index;
    }

    // 18 Dec, author. The wrist receives the moving props' shadows, bounce
    // and exposure. It never writes into the static lighting cache.
    WatchGL watch;
    // 21 Dec, author. The filter, ash, light and smoke all follow this frame's two endpoints.
    final float[] attach=new float[13];
    private WatchShape paperTube;
    private final Matrix4f tubeAxis=new Matrix4f(),tubeModel=new Matrix4f();
    private final Matrix3f tubeNormal=new Matrix3f();
    private final Vector3f axisPaper=new Vector3f(),upPaper=new Vector3f();
    private final float[] priorPaper=new float[4],priorSurface=new float[4];

    private float coalNight(){
        return cycle()?Math.max(0f,1f-dayV.day*5f):1f;
    }

    private void section(float from,float length,float width,float r,float g,float b,float emit){
        tubeModel.set(tubeAxis).translate(0,0,from).scale(width,width,length);
        uniform(pRoom.u("uModel"),tubeModel);
        uniform3(pRoom.u("uNormalMat"),tubeModel.normal(tubeNormal));
        glVertexAttrib4f(3,r,g,b,0);
        glUniform1f(pRoom.u("uEmit"),emit);
        glDrawElements(GL_TRIANGLES,paperTube.n,GL_UNSIGNED_INT,0L);
    }

    private void cigarette(){
        if(emberGlow<0||emberShown<=0)return;
        axisPaper.set(emberX-attach[0],emberY-attach[1],emberZ-attach[2]);
        float len=axisPaper.length();
        if(len<.001f||len>.14f*U)return;
        if(paperTube==null){
            paperTube=new WatchShape();
            for(int i=0;i<24;i++){
                double angle=i*Math.PI/6;
                paperTube.point(Math.cos(angle),Math.sin(angle),i/12);
            }
            paperTube.ring(12,true);
            for(int i=1;i<11;i++){paperTube.tri(0,i+1,i);paperTube.tri(12,i+12,i+13);}
            paperTube.upload();
        }
        axisPaper.normalize();
        if(Math.abs(axisPaper.y)>.94f)upPaper.set(1,0,0);else upPaper.set(0,1,0);
        tubeAxis.translation(attach[0],attach[1],attach[2]).rotateTowards(axisPaper,upPaper);
        glGetVertexAttribfv(3,GL_CURRENT_VERTEX_ATTRIB,priorPaper);
        glGetVertexAttribfv(4,GL_CURRENT_VERTEX_ATTRIB,priorSurface);
        glVertexAttrib1f(4,0);
        bindTexture(12,white1);
        glBindVertexArray(paperTube.vao);
        float radius=.0044f*U;
        section(0,.255f*len,radius,.52f,.245f,.086f,0);
        section(.255f*len,.645f*len,radius,.81f,.78f,.69f,0);
        section(.9f*len,.065f*len,radius*.98f,.15f,.127f,.114f,0);
        section(.965f*len,.035f*len,radius*.91f,.41f,.067f,.012f,coalNight()*(.29f+1.55f*emberGlow));
        glUniform1f(pRoom.u("uEmit"),0);
        glVertexAttrib4fv(3,priorPaper);glVertexAttrib4fv(4,priorSurface);
    }

    private void drawWrist(){
        if(watch==null&&emberGlow<0)return;
        glUseProgram(pRoom.id);
        glDepthMask(true);glDepthFunc(GL_LEQUAL);
        try{
            cigarette();
            if(watch==null)return;
            watch.inspected=attach[12]!=0?attach:null;
            // 21 Dec, author. Same paint path as opaque moving props, without
            // evaluating the windows, hanging lights or yard on the player's arms.
            Program paint=surfacesT&&earlyT?bySurfaceT[MIXED_T]:pRoom;
            // The counter uses the same mixed shader immediately after the wrist.
            // Keep the dry foreground overrides scoped to this draw only.
            try{
                if(paint!=pRoom){
                    glUseProgram(paint.id);
                    glUniform1i(paint.u("uCanSettle6"),0);
                    glUniform1i(paint.u("useTable6"),0);
                }
                watch.draw(view,proj,viewProj,width,height,white1,paint.u("uModel"),
                    paint.u("uNormalMat"),paint.u("uEmit"),cycle()?dayV.day:0);
            }finally{
                if(paint!=pRoom){
                    glUseProgram(paint.id);
                    uniform(paint.u("uModel"),identity);
                    uniform3(paint.u("uNormalMat"),identity3);
                    glUniform1f(paint.u("uEmit"),0);
                    glUniform1i(paint.u("uCanSettle6"),winter()?1:0);
                    glUniform1i(paint.u("useTable6"),winter()&&hasRetainedVI&&wroteVI?1:0);
                }
            }
        }finally{
            glUseProgram(pRoom.id);
            glUniform1f(pRoom.u("uEmit"),0);
            glDepthMask(true);glDisable(GL_BLEND);
        }
    }

    private void updateLights(float time) {
        if(bulbCount!=LAMPS-1)throw new IllegalStateException("Garland changed: "+bulbCount);
        lightsActive=garlandNow>0f?LAMPS:1;
        float sin=(float)Math.sin(time*5.2f), fast=(float)Math.sin(time*13.3f);
        positions[0]=-1.52f+.0035f*sin+.001f*fast;
        positions[1]=1.166f+.004f*fast+.002f*sin-.043f*wickDown;
        positions[2]=4.03f+.003f*(float)Math.sin(time*7.7f);
        positions[3]=OIL_RANGE;
        float k=(.474f+.021f*sin+.009f*fast)*(1-.94f*wickDown);
        if((lighting&FLAME)!=0){
            float draft=winter()?windVI.at(3.96f):gustAt(time), alive=1-.79f*wickDown;
            float curl=(float)Math.sin(time*8.83f+.77f*Math.sin(time*4.2f));
            positions[0]+=(.0076f*draft+.0022f*curl)*alive;
            positions[1]+=(.0023f*curl-.0066f*draft)*alive;
            positions[2]+=(.0032f*curl+.0031f*draft)*alive;
            k*=1.f+.025f*curl+draft*(.058f*fast-.075f);
        }
        if(activeIV()&&optionIV(AIRFLOW))k=windOnFlame(k);
        radiance[0]=radiance[1]=radiance[2]=0f;
        for(int i=1;i<lightsActive;i++){
            int n=(i-1)*3;
            positions[i*4]=bulbsNow.get(n)/U;
            positions[i*4+1]=bulbsNow.get(n+1)/U;
            positions[i*4+2]=bulbsNow.get(n+2)/U;
            positions[i*4+3]=STRING_RANGE;
            k=garlandNow*(.393f+.012f*(float)Math.sin(6.7f*time+i*3.1f));
            for(int j=0;j<3;j++)radiance[i*3+j]=k*(GarlandPalette.colour==null ? BULB_COLS.get(n+j) : GarlandPalette.colour[j]);
        }
        if(cycle()) lightStringV(time);
        if(actorLighting!=null) actorLighting.publish(cycle(),dayV,positions,radiance,lightsActive);
        pointBuffer.clear();pointBuffer.put(positions).flip();
        powerBuffer.clear();powerBuffer.put(radiance).flip();
    }

    private void stageLights(Program p) {
        bindTexture(2,pointDepth);
        glUniform1i(p.u("uPointMap"),2);
        glUniform1i(p.u("uCount"),(lighting&LOCAL)!=0?lightsActive:0);
        glUniform4fv(p.u("uAt"),pointBuffer);
        glUniform3fv(p.u("uTint"),powerBuffer);
        if(winter()&&p==airIV&&tune(WEATHER)&&lightsActive>1){
            float z=-30;
            for(int i=1;i<lightsActive;i++)z=Math.max(z,positions[i*4+2]);
            // Same hard radius as warmMist, rounded out, in metres.
            glUniform1f(p.u("warmReachT"),Math.min(-3.8f,z+2.976f));
        }
        if(winter()&&(p==roomIV||p==relightVI))glUniform4fv(p.u("uOrigin6"),originsVI);
        if(cycle() && lightsActive>1) {
            int origins=p.u("uWireOrigins");
            if(origins>=0)glUniform4fv(origins,winter()?originsVI:pointBuffer);
        }
    }

    private void stageRoom(Program p) {
        if(lighting==0)return;
        stageLights(p);
        bindTexture(7,pointDepth);
        glBindSampler(7,pointComparison);
        glUniform1i(p.u("uPointCmp"),7);
        glActiveTexture(GL_TEXTURE0+3);glBindTexture(GL_TEXTURE_3D,roomField);
        glActiveTexture(GL_TEXTURE0+4);glBindTexture(GL_TEXTURE_3D,closeField);
        glUniform1i(p.u("uRoom"),3);glUniform1i(p.u("uClose"),4);
        bindTexture(5,contactField);glUniform1i(p.u("uTouch"),5);
        bindTexture(6,sillDepth);glUniform1i(p.u("uSills"),6);
        glUniform1i(p.u("uMode"),lighting);
        glUniform3f(p.u("uEye"),eye.x,eye.y,eye.z);
        glUniform1f(p.u("uFestoon"),cycle()?wirePowerV:garlandNow);
        glUniform1f(p.u("uFire"),radiance[0]/.474f);
        uniform(p.u("uSillA"),spillA);uniform(p.u("uSillB"),spillB);
    }

    private void stageShadows(float time){
        if(lighting==0)return;
        updateLights(time);
        if(cycle()) uploadWeatherV(time);
        glDisable(GL_BLEND);glEnable(GL_DEPTH_TEST);glDepthFunc(GL_LESS);glDepthMask(true);
        glColorMask(false,false,false,false);
        glUseProgram(pShadow.id);
        glUniform1i(pShadow.u("uTexture"),8);
        if((lighting&CONTACT)!=0&&contactDueVI){
            glBindFramebuffer(GL_FRAMEBUFFER,touchFbo);
            glClear(GL_DEPTH_BUFFER_BIT);
            // Metres. The first millimetres of height control the narrowest dark line.
            above(-3.74f,.334f,1.1031f,2.88f,.99f,.344f,0,0,3072,1024);
            above(-6.1f,-8.12f,.0066f,12.2f,12.62f,.72f,0,1024,1536,1664);
            above(-1.88f,-5.63f,.816f,1.26f,1.26f,.32f,1536,1024,768,768);
            above(1.62f,-4.93f,.816f,1.26f,1.26f,.32f,2304,1024,768,768);
            above(-3.16f,3.64f,.961f,3.94f,.82f,.40f,1536,1792,1536,368);
            above(-3.48f,.735f,1.10745f,.40f,.29f,.138f,1536,2160,768,552);
            above(-.86f,.334f,1.1031f,5.04f,.99f,.344f,2304,2160,768,224);
            glBindFramebuffer(GL_FRAMEBUFFER,contactFbo);
            glViewport(0,0,CONTACT_W,CONTACT_H);
            glColorMask(true,true,true,true);
            glDisable(GL_DEPTH_TEST);
            glUseProgram(footprint.id);
            bindTexture(10,touchDepth);
            glUniform1i(footprint.u("uHeight"),10);
            glBindVertexArray(noMeshVao);
            glDrawArrays(GL_TRIANGLES,0,3);
            bindTexture(10,contactField);
            glGenerateMipmap(GL_TEXTURE_2D);
            glUseProgram(pShadow.id);
            glEnable(GL_DEPTH_TEST);
            glColorMask(false,false,false,false);
        }
        mark("contact");
        if((lighting&SKYMAP)!=0&&sillsDueVI){
            glBindFramebuffer(GL_FRAMEBUFFER,sillFbo);
            glClear(GL_DEPTH_BUFFER_BIT);
            glViewport(0,0,2048,1024);lightDraw(spillA,-1,0);
            glViewport(2048,0,2048,1024);lightDraw(spillB,-1,0);
        }
        mark("sills");
        if((lighting&LOCAL)!=0){
            glBindFramebuffer(GL_FRAMEBUFFER,pointFbo);
            planPointVI(time);
            // 21 Dec, author. The old shelf lantern is gone. Keep the atlas
            // layout and socket IDs, but never render a shadow for slot zero.
            for(int i=1;i<lightsActive;i++){
                if(subsetVI&&!litDueVI[i])continue;
                if((lighting&(TRANSFER|REALTIME))==0&&!viewProj.testSphere(positions[4*i]*U,positions[4*i+1]*U,positions[4*i+2]*U,positions[4*i+3]*U))continue;
                for(int f=0;f<6;f++){
                    glViewport((6*((i-1)%3)+f)*FACE,OIL+(i-1)/3*FACE,FACE,FACE);
                    cube(i,f);
                    lightDraw(depthMatrix,i,f);
                }
            }
        }
        glColorMask(true,true,true,true);
    }

    private boolean coveredT;
    private void prepass(){
        coveredT=false;
        if(lighting==0 || "false".equals(zMode))return;
        if(!economise() && "auto".equals(zMode) && width*height<((garlandNow>0&&(lighting&LOCAL)!=0)?1036800:1800000))return;
        glColorMask(false,false,false,false);
        Program zRoom=(lighting&MIRROR)!=0 ? depthII : this.zRoom;
        if(winter()){zRoom=zBankVI;coveredT=true;}
        useRoom(zRoom);
        if(winter())sendFieldVI(zRoom);
        drawParts(zRoom,false);
        if(standInsShown){
            bindTexture(12,white1);
            for(int h=0;h<HEROES;h++)drawCapsules(zRoom,heroCaps,h*CAPSULES*CAPSULE,heroCount[h],null,false);
        }
        glColorMask(true,true,true,true);
    }

    private void above(float x,float z,float y,float w,float h,float reach,int left,int top,int pixels,int rows){
        float sx=2/(w*U),sz=2/(h*U),sy=2/(reach*U);
        float side=.39f,back=.68f;
        depthMatrix.set(sx,0,0,0, -side*sx,back*sz,sy,0, 0,sz,0,0,
            -1-2*(x-side*y)/w,-1-2*(z+back*y)/h,-1-2*y/reach,1);
        glViewport(left,top,pixels,rows);
        lightDraw(depthMatrix,-1,0);
    }

    private void cube(int i,int f) {
        cube(i,f,i==0?.022f:.046f);
    }

    private void cube(int i,int f,float near) {
        float x=positions[i*4],y=positions[i*4+1],z=positions[i*4+2];
        float far=positions[i*4+3];
        float k=(far+near)/(far-near),b=-2*near*far/(far-near),sign=(f&1)==0?1:-1;
        float a=f<2?sign:0, c=f>=2&&f<4?sign:0, d=f>=4?sign:0;
        float X=f<2?0:1,Z=f<2?1:0,Y=f>=2&&f<4?0:1,T=1-Y;
        float r=-a*x-c*y-d*z;
        depthMatrix.set(X/U,0,a*k/U,a/U, 0,Y/U,c*k/U,c/U, Z/U,T/U,d*k/U,d/U,
            -X*x-Z*z,-Y*y-T*z,r*k+b,r);
    }

    private void lightDraw(Matrix4f project,int i,int f) {
        long atT=CPU_T?System.nanoTime():0;
        uniform(pShadow.u("uLightViewProj"),project);
        uniform(pShadow.u("uModel"),identity);
        int slot=i*6+f;
        float x=i<0?0:positions[4*i]*U,y=i<0?0:positions[4*i+1]*U,z=i<0?0:positions[4*i+2]*U;
        float range=i<0?0:positions[i*4+3]*U;
        boolean batched=tune(SUBMISSION);
        if(batched&&i>=0)faceT(slot);
        else for(int j=0;j<still.size();j++){
            Part part=still.get(j);
            if(part.glass||part.outside)continue;
            if(i>=0&&(part.pointsIndex==0||part.limit[slot+1]==part.limit[slot]))continue;
            if(i<0&&!project.testSphere(part.bounds.x,part.bounds.y,part.bounds.z,part.extent))continue;
            bindTexture(8,shadeSheet(part));glBindVertexArray(part.vao);
            if(i<0)glDrawElements(GL_TRIANGLES,part.indexCount,GL_UNSIGNED_INT,0);
            else{
                glBindBuffer(GL_ELEMENT_ARRAY_BUFFER,part.pointsIndex);
                castFaceT(part,slot);
                glBindBuffer(GL_ELEMENT_ARRAY_BUFFER,part.ibo);
            }
            endSheet(part);
        }
        if(CPU_T)atT=spentT(atT,8);
        for(int j=0;j<moving.size();j++){
            Part p=moving.get(j);
            if(p.hidden||p.glass||(p.moves==PAGE&&p.pageFrom<0f)||(p.moves==PENCIL&&pencilGone)||(p.moves==BOTTLE&&bottleGone))continue;
            if(p.moves==WindModel.MOVE&&i>=0&&!shadowDebrisVI(x,y,z,range,f))continue;
            if(p.moves==GARLAND&&i>0)continue;
            if(i>0&&p.moves==SWAG)continue; // a light's wire ends exactly at its own emitter
            if(batched)objectCenter.set(p.lampCenterT);
            else p.now.transformPosition(p.bounds,objectCenter);
            float e=p.extent+(p.moves==PAGE?p.length:p.moves==PAPER||p.moves==PINNED?.11f:0);
            if(p.moves>=PLUSH)e+=.38f;
            if(i>=0&&!intersects(objectCenter.x-x,objectCenter.y-y,objectCenter.z-z,e,range,f))continue;
            if(i<0&&p.moves!=GARLAND&&p.moves!=SWAG&&!project.testSphere(objectCenter.x,objectCenter.y,objectCenter.z,e))continue;
            uniform(pShadow.u("uModel"),p.now);
            bindTexture(8,shadeSheet(p));glBindVertexArray(p.vao);
            if(p.moves==PAPER||p.moves==PINNED)glUniform3f(pShadow.u("uFlutter"),p.lift,p.phase,p.length);
            if(p.moves==PAGE)glUniform3f(pShadow.u("uPage"),p.pageAngle,p.pageLag,p.length);
            swayOn(pShadow,p);
            glDrawElements(GL_TRIANGLES,p.indexCount,GL_UNSIGNED_INT,0);
            swayOff(pShadow,p);endSheet(p);
            if(p.moves==PAPER||p.moves==PINNED)glUniform3f(pShadow.u("uFlutter"),0,0,0);
            if(p.moves==PAGE)glUniform3f(pShadow.u("uPage"),0,0,0);
        }
        if(CPU_T)atT=spentT(atT,9);
        if(batched){
            castActorsT(project,i,f,x,y,z,range);
            if(CPU_T)spentT(atT,10);
            return;
        }
        bindTexture(8,white1);
        for(int h=0;h<HEROES;h++){
            int at=h*CAPSULES*CAPSULE;
            for(int j=0;j<heroCount[h];j++,at+=CAPSULE){
                float ax=heroCaps[at],ay=heroCaps[at+1],az=heroCaps[at+2];
                float bx=heroCaps[at+3],by=heroCaps[at+4],bz=heroCaps[at+5];
                float cx=(ax+bx)*.5f,cy=(ay+by)*.5f,cz=(az+bz)*.5f;
                float r=heroCaps[at+6]+Math.max(Math.abs(ax-bx),Math.max(Math.abs(ay-by),Math.abs(az-bz)))*.5f;
                if(i>=0?!intersects(cx-x,cy-y,cz-z,r,range,f):!project.testSphere(cx,cy,cz,r*1.72f))continue;
                drawCapsules(pShadow,heroCaps,at,1,null,false);
            }
        }
        if(CPU_T)spentT(atT,10);
    }

// Winter bar, study II (15 Dec, author). Keep every program used by I intact.
    static final int WIND=64,MIRROR=128,THIN=256,DEEP=512,BEAMS=1024,FLAME=2048,ADAPT=4096,MICRO=8192;
    static final int ALL_LIGHTS=16383,EXTRA=ALL_LIGHTS&~63;
    private static final int RW=896,RH=504;
    private Program roomII,skyII,puffII,airII,motesII,finalII,depthII,reflectedII,meterII,skyI,puffI;
    private int deepRoom,deepCounter,captures,reflectFbo,reflectColor,reflectDepth,meterIndex;
    private final int[] meterTexture=new int[2],meterFbo=new int[2];
    private final Matrix4f inVarnish=new Matrix4f();
    private final Vector3f bottleFoot=new Vector3f(),bottleTop=new Vector3f();
    private final FloatBuffer clearDark=BufferUtils.createFloatBuffer(4);
    private final FloatBuffer clearNeutral=BufferUtils.createFloatBuffer(4).put(0,1f);
    private boolean walking,wasWalking,reflectVisible;
    public void walking(boolean value){walking=value;}
    private String stormFile(String name) throws IOException {
        return winterFiles.text("storm",name);
    }
    private ByteBuffer readField(String name,int expected) throws IOException {
        return winterFiles.buffer(name+".bin", expected);
    }

    private void stormInit(){
        skyI=pSky;puffI=pPuff;
        try{
            String hdr=shaderText.get("room.frag");
            String head=hdr.substring(0,hdr.indexOf("void main()"));
            String main=hdr.substring(hdr.indexOf("void main()"),hdr.indexOf("// Reflected sky on the two returns"));
            String world=stormFile("weather.glsl"), local=shaderFile("lights.glsl");
            String surface=shaderFile("surface.glsl");
            main=main.replace("street(metres, normal, albedo, length(toEye) * 1.22)",
                    "street(metres, normal, albedo, length(toEye) * 1.22) * outdoorVeil(metres)");
            shaderText.put("storm.vert",shaderText.get("surface.vert").replace("out vec3 vWorld;",
                    "out vec3 beadNormal;\nout vec3 vWorld;")
                .replace("vFinish = int(aFinish);", "vFinish = int(aFinish); beadNormal = vec3(0.);"
                    +" if (vFinish==8 && aUv.x*2048.>1440. && aUv.x*2048.<1540. && abs(aUv.y*4096.-1878.)<56.) {"
                    +" vec3 center=aPos.x<.041 ? vec3(.015886,.248149,.063356):vec3(.066578,.235811,.052257);"
                    +" beadNormal=uNormalMat*((aPos-center)*vec3(.97,.90,1.18)); }"));
            shaderText.put("storm.frag",head+world+local+surface+stormFile("details.glsl")+
                stormFile("polish.glsl")+stormFile("wick.glsl")+main+stormFile("shading.glsl"));
            shaderText.put("zEye.frag",shaderText.get("shadow.frag").replace("in vec2 vUv;",
                "in vec2 vUv;\nflat in int vFinish;").replace("if (texture",
                "if (vFinish==8 && abs(vUv.x*2048.-1590.)<50. && abs(vUv.y*4096.-1878.)<56.) discard;\n if (texture"));
            shaderText.put("reflected.frag",stormFile("reflected.frag").replace("// @wind",world));
            String sky=shaderText.get("sky.frag");
            shaderText.put("winter.frag",sky.replace("void main()",world+"void main()")
                .replace("vec4(col * 1.12,","vec4(col * 1.12 * outdoorVeil(p * 1.22),"));
            String shafts=shaderText.get("air.frag");
            shaderText.put("shafts.frag",shafts.substring(0,shafts.indexOf("void main()"))+world+local+stormFile("shafts.glsl"));
            String motes=shaderText.get("dust.vert");
            shaderText.put("crystals.vert",motes.replace("void main()",world+"void main()")
                .replace("vLit=vec3(transmission);","vLit=vec3(transmission*shaftPower(p*1.22)*1.24);"));
            String puffs=shaderText.get("puff.vert");
            shaderText.put("smoke.vert",puffs.replace("void main()",world+"void main()")
                .replace("vColor = colour;",stormFile("smoke.glsl")));
            shaderText.put("look.frag",stormFile("look.frag"));
            shaderText.put("meter.frag",stormFile("meter.frag"));
            roomII=program("storm.vert","storm.frag");
            depthII=program("surface.vert","zEye.frag");
            reflectedII=program("surface.vert","reflected.frag");
            skyII=program("quad.vert","winter.frag");
            airII=program("quad.vert","shafts.frag");
            puffII=program("smoke.vert","puff.frag");
            motesII=program("crystals.vert","dust.frag");
            finalII=program("quad.vert","look.frag");
            meterII=program("quad.vert","meter.frag");
            glActiveTexture(GL_TEXTURE0+1);
            deepRoom=field("bounce-room",61,16,63);
            deepCounter=field("bounce-counter",140,24,54);
            ByteBuffer atlas=readField("reflections",36*256*256*8);
            captures=glGenTextures();
            glBindTexture(GL_TEXTURE_2D_ARRAY,captures);
            glTexImage3D(GL_TEXTURE_2D_ARRAY,0,GL_RGBA16F,256,256,36,0,GL_RGBA,GL_HALF_FLOAT,atlas);
            glTexParameteri(GL_TEXTURE_2D_ARRAY,GL_TEXTURE_MIN_FILTER,GL_LINEAR_MIPMAP_LINEAR);
            glTexParameteri(GL_TEXTURE_2D_ARRAY,GL_TEXTURE_MAG_FILTER,GL_LINEAR);
            glTexParameteri(GL_TEXTURE_2D_ARRAY,GL_TEXTURE_WRAP_S,GL_CLAMP_TO_EDGE);
            glTexParameteri(GL_TEXTURE_2D_ARRAY,GL_TEXTURE_WRAP_T,GL_CLAMP_TO_EDGE);
            glGenerateMipmap(GL_TEXTURE_2D_ARRAY);
            glBindTexture(GL_TEXTURE_2D_ARRAY,0);
            reflectColor=target(GL_RGBA16F,RW,RH,GL_RGBA,GL_FLOAT,GL_LINEAR);
            glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MIN_FILTER,GL_LINEAR_MIPMAP_LINEAR);
            glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MAX_LEVEL,6);
            glGenerateMipmap(GL_TEXTURE_2D);
            reflectDepth=target(GL_DEPTH_COMPONENT24,RW,RH,GL_DEPTH_COMPONENT,GL_FLOAT,GL_NEAREST);
            reflectFbo=colorFbo(reflectColor);
            glFramebufferTexture2D(GL_FRAMEBUFFER,GL_DEPTH_ATTACHMENT,GL_TEXTURE_2D,reflectDepth,0);
            check("varnish");
            for(int i=0;i<2;i++){
                meterTexV[i]=target(GL_R32F,1,1,GL_RED,GL_FLOAT,GL_NEAREST);
                meterFboV[i]=colorFbo(meterTexV[i]);
                glClearBufferfv(GL_COLOR,0,clearNeutral);
                meterTexture[i]=target(GL_R16F,1,1,GL_RED,GL_FLOAT,GL_NEAREST);
                meterFbo[i]=colorFbo(meterTexture[i]);
                glClearBufferfv(GL_COLOR,0,clearNeutral);
            }
        }catch(IOException e){throw new IllegalStateException("Winter study II",e);}
    }
    private void selectStorm(){
        boolean next=(lighting&EXTRA)!=0;
        if(next){pRoom=roomII;pFinal=finalII;}
        pSky=(lighting&WIND)!=0?skyII:skyI;
        pPuff=(lighting&BEAMS)!=0?puffII:puffI;
        if((lighting&BEAMS)!=0){pAir=airII;pMotes=motesII;}
    }
    private void stormTime(Program p,float time,float gust){
        glUniform4f(p.u("uWeather"),time,gust,(lighting&WIND)!=0?1:0,windOut);
        if(activeIV()) climateIV(p);
    }

    // The page can lift and the held model can deform. Keep those conservative.
    private boolean aboveVarnish(Part p){
        if(p.moves==WindModel.MOVE)return false;
        if(p.moves>=PLUSH||p.moves==PAGE)return true;
        p.now.transformPosition(p.bounds,objectCenter);
        float e=p.extent+(p.moves==PAPER||p.moves==PINNED?.11f:.02f);
        return objectCenter.y+e>=1.103f*U && objectCenter.y-e<=2.181f*U &&
            objectCenter.z+e>=.219f*U && objectCenter.z-e<=1.491f*U;
    }

    private void drawCounterImage(float time,float gust){
        reflectVisible=eye.y*1.22f>1.102f && viewProj.testAab(-3.74f*U,1.08f*U,.30f*U,4.2f*U,1.12f*U,1.36f*U);
        if(!reflectVisible)return;
        // Project the scene from below the top. A fragment clip keeps the back of the
        // counter out of its own reflection and allows the page and toy to move.
        glBindFramebuffer(GL_FRAMEBUFFER,reflectFbo);
        glViewport(0,0,RW,RH);
        glClearBufferfv(GL_COLOR,0,clearDark);
        glClear(GL_DEPTH_BUFFER_BIT);
        useRoom(reflectedII);
        inVarnish.set(viewProj).translate(0,2*1.1031f*U,0).scale(1,-1,1);
        uniform(reflectedII.u("uViewProj"),inVarnish);
        stormTime(reflectedII,time,gust);
        glUniform1f(reflectedII.u("uFire"),radiance[0]/.474f);
        glUniform1f(reflectedII.u("uLights"),cycle()?wirePowerV:garlandNow);
        drawParts(reflectedII,false);
        bindTexture(11,reflectColor);
        glGenerateMipmap(GL_TEXTURE_2D);
    }

    private void stormRoom(float time,float gust){
        Program p=pRoom;
        stormTime(p,time,gust);
        if((lighting&DEEP)!=0){
            glActiveTexture(GL_TEXTURE0+3);glBindTexture(GL_TEXTURE_3D,deepRoom);
            glActiveTexture(GL_TEXTURE0+4);glBindTexture(GL_TEXTURE_3D,deepCounter);
        }
        glActiveTexture(GL_TEXTURE0+10);glBindTexture(GL_TEXTURE_2D_ARRAY,captures);
        glUniform1i(p.u("uRooms"),10);
        bindTexture(11,reflectColor);
        glUniform1i(p.u("uVarnish"),11);
        glUniform2f(p.u("uVarnishUV"),1f/width,1f/height);
        glUniform1i(p.u("uVarnishOn"),reflectVisible?1:0);
        // Rigid bottle placement is read after the same tip/roll pose as in the main view.
        boolean found=false;
        if(!bottleGone)for(int j=0;j<moving.size();j++){
            Part part=moving.get(j);
            if(part.moves!=BOTTLE||part.hidden)continue;
            part.now.transformPosition(bottleFoot.zero()).mul(1.22f);
            part.now.transformPosition(bottleTop.set(0,.3f*U,0)).mul(1.22f);
            found=true;break;
        }
        glUniform4f(p.u("uBottle"),bottleFoot.x,bottleFoot.y,bottleFoot.z,found?1:0);
        glUniform3f(p.u("uStopper"),bottleTop.x,bottleTop.y,bottleTop.z);
    }

    // The fifth study also runs the meter when standing still at the bar.
    private void updateMeter(int shown,float dt){
        if(!walking&&!cycle()){wasWalking=false;return;}
        if((lighting&ADAPT)==0)return;
        int target=1-meterIndex;
        glBindFramebuffer(GL_FRAMEBUFFER,meterFbo[target]);
        glViewport(0,0,1,1);
        glUseProgram(meterII.id);
        bindTexture(8,shown);bindTexture(9,meterTexture[meterIndex]);
        glUniform1i(meterII.u("uPicture"),8);
        glUniform1i(meterII.u("uPrior"),9);
        glUniform2f(meterII.u("uStepEye"),dt,wasWalking?1:0);
        glBindVertexArray(noMeshVao);
        glDrawArrays(GL_TRIANGLES,0,3);
        meterIndex=target;wasWalking=true;
    }
    private void stormFinal(float time,float gust){
        stormTime(pFinal,time,gust);
        bindTexture(10,meterTexture[meterIndex]);bindTexture(11,depthTex);
        glUniform1i(pFinal.u("uMeter"),10);
        glUniform1i(pFinal.u("uDepth"),11);
        glUniform1i(pFinal.u("uAdjust"),(walking||cycle())&&(lighting&ADAPT)!=0?1:0);
        uniform(pFinal.u("uVP"),viewProj);
        glUniform1f(pFinal.u("uHeat"),(lighting&FLAME)!=0?radiance[0]/.474f:0);
        glUniform1f(pFinal.u("uLens"),proj.m11());
    }
    private void stormRelease(){
        if(skyI!=null)pSky=skyI;
        if(puffI!=null)pPuff=puffI;
        for(Program p:new Program[]{roomII,airII,motesII,skyII,puffII,finalII,reflectedII,depthII,meterII})
            if(p!=null)glDeleteProgram(p.id);
        for(int tex:new int[]{deepRoom,deepCounter,captures,reflectColor,reflectDepth,meterTexture[0],meterTexture[1]})
            if(tex!=0)glDeleteTextures(tex);
        for(int fbo:new int[]{reflectFbo,meterFbo[0],meterFbo[1]})if(fbo!=0)glDeleteFramebuffers(fbo);
    }

// Third winter study, 15 Dec, author. All state and resources are private to this viewer.
    private static final int TRANSFER=16384,AREA=32768,REALTIME=65536,OPTICS=131072,
        VAPOUR=262144,PILE=524288,PRINT=1048576,STEADY=2097152,TRACING=4194304,
        ALL_RAYS=8388607,THIRD=ALL_RAYS&~ALL_LIGHTS;
    private static final int FACE_R=80, CAUSTIC_R=384;
    private Program roomIII,airIII,finalIII,toneIII,toneI,puffIII,reduceIII,traceIII,sendIII,prismIII,strands;
    private int nodesIII,linksIII,radianceIII,radioFbo,rayColor,rayFbo,softDepth,caustic,causticFbo;
    private int historyIndex,previousMode=-1;
    private final int[] lightHistory=new int[2],historyFbo=new int[2];
    private final Matrix4f prevProjection=new Matrix4f(),poseInverse=new Matrix4f();
    private final Vector3f priorEye=new Vector3f(),beadAt=new Vector3f(),glassAt=new Vector3f(),
            plushA=new Vector3f(),plushB=new Vector3f(),doorMid=new Vector3f(),shaftA=new Vector3f(),shaftB=new Vector3f();
    private final FloatBuffer transforms=BufferUtils.createFloatBuffer(16*8),centres=BufferUtils.createFloatBuffer(9);
    private final FloatBuffer heroLinks=BufferUtils.createFloatBuffer(8*HEROES*CAPSULES);
    private final FloatBuffer heroBoxes=BufferUtils.createFloatBuffer(4*HEROES);
    private final Part[] rayParts=new Part[8];
    private boolean readyRayParts,bottlePresent;
    private int rayVisibility=0,raysVisible=0;
    private float oldG,oldFov;
    private String rayFile(String name) throws IOException {
        return winterFiles.text("rays",name);
    }
    private int tableIII(String name,int w,int h)throws IOException{
        ByteBuffer data=readField(name,w*h*16);
        int id=target(GL_RGBA32F,w,h,GL_RGBA,GL_FLOAT,GL_NEAREST);
        glTexSubImage2D(GL_TEXTURE_2D,0,0,0,w,h,GL_RGBA,GL_FLOAT,data);
        return id;
    }
    private void rayInit(){
        toneI=pTone;
        try{
            String hdr=shaderText.get("room.frag");
            String head=hdr.substring(0,hdr.indexOf("void main()"));
            String main=hdr.substring(hdr.indexOf("void main()"),hdr.indexOf("// Reflected sky on the two returns"));
            String world=stormFile("weather.glsl"),local=shaderFile("lights.glsl");
            String surface=shaderFile("surface.glsl")
                .replace("mat2 rotate=turn(pixelNoise(gl_FragCoord.xy)*.78);",
                    "mat2 rotate=turn(enabled(2097152)?.374:pixelNoise(gl_FragCoord.xy)*.78);");
            main=main.replace("street(metres, normal, albedo, length(toEye) * 1.22)",
                  "street(metres, normal, albedo, length(toEye) * 1.22) * outdoorVeil(metres)");
            shaderText.put("rays.frag",head+world+local+surface+stormFile("details.glsl")+
                rayFile("response.glsl")+rayFile("polish.glsl")+rayFile("wick.glsl")+main+rayFile("shading.glsl"));
            String q="#version 330 core\nin vec2 vUv;\nout vec4 fragColor;\n"+world+local+rayFile("shared.glsl");
            shaderText.put("transport.frag",q+rayFile("transfer.glsl"));
            shaderText.put("probe.frag",q+rayFile("trace.glsl"));
            shaderText.put("lightpath.vert","#version 330 core\n"+world+rayFile("lightpath.glsl"));
            shaderText.put("lightpath.frag",rayFile("splat.frag"));
            shaderText.put("steady.frag",rayFile("steady.frag"));
            shaderText.put("print.frag",rayFile("print.frag"));
            shaderText.put("tone3.frag",rayFile("tone.frag"));
            String shafts=shaderText.get("air.frag");
            shaderText.put("volume.frag",shafts.substring(0,shafts.indexOf("void main()"))+world+local+rayFile("volume.glsl"));
            String puffs=shaderText.get("puff.vert");
            shaderText.put("haze.vert",puffs.replace("void main()",world+"void main()")
                .replace("vColor = colour;",rayFile("haze.glsl")));
            shaderText.put("nap.vert",rayFile("nap.vert"));
            shaderText.put("nap.frag",rayFile("nap.frag"));
            strands=program("nap.vert","nap.frag");
            roomIII=program("storm.vert","rays.frag");
            sendIII=program("quad.vert","transport.frag");
            traceIII=program("quad.vert","probe.frag");
            prismIII=program("lightpath.vert","lightpath.frag");
            airIII=program("quad.vert","volume.frag");
            puffIII=program("haze.vert","puff.frag");
            reduceIII=program("quad.vert","steady.frag");
            finalIII=program("quad.vert","print.frag");
            toneIII=program("quad.vert","tone3.frag");
            glActiveTexture(GL_TEXTURE0+13);
            long bytes=winterFiles.file("trees.bin").length();
            if(bytes<32768||bytes%32768!=0||bytes>24L*1024*1024)throw new IOException("Incomplete mesh hierarchy");
            nodesIII=tableIII("trees",2048,(int)(bytes/32768));
            linksIII=tableIII("links",1536,864);
            radianceIII=target(GL_RGBA16F,64,576,GL_RGBA,GL_FLOAT,GL_LINEAR);
            radioFbo=colorFbo(radianceIII);
            rayColor=target(GL_RGBA16F,6*FACE_R,3*FACE_R,GL_RGBA,GL_FLOAT,GL_LINEAR);
            glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MIN_FILTER,GL_LINEAR_MIPMAP_LINEAR);
            glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MAX_LEVEL,3);
            glGenerateMipmap(GL_TEXTURE_2D);
            rayFbo=colorFbo(rayColor);
            // Retain a complete depth sampler for earlier lighting presets.
            softDepth=target(GL_DEPTH_COMPONENT24,1,1,GL_DEPTH_COMPONENT,GL_FLOAT,GL_NEAREST);
            caustic=target(GL_RGBA16F,CAUSTIC_R*2,CAUSTIC_R,GL_RGBA,GL_FLOAT,GL_LINEAR);
            causticFbo=colorFbo(caustic);
        }catch(IOException e){throw new IllegalStateException("Rays",e);}
    }

    private void selectRays(){
        pTone=toneI;
        if((lighting&THIRD)==0)return;
        pRoom=roomIII;
        if((lighting&VAPOUR)!=0){pAir=airIII;pPuff=puffIII;}
        if((lighting&PRINT)!=0){pFinal=finalIII;pTone=toneIII;}
    }

    private void rayObjects(){
        if(!readyRayParts){
            int lamp=5;
            for(int j=0;j<moving.size();j++){
                Part p=moving.get(j);
                int i=switch(p.moves){case PLUSH->1;case BOTTLE->2;case DOOR->3;case PENCIL->4;case LAMP->lamp++;default->0;};
                if(i>0&&i<8)rayParts[i]=p;
            }
            readyRayParts=true;
        }
        transforms.clear();identity.get(0,transforms);
        rayVisibility=1;
        for(int i=1;i<8;i++){
            Part p=rayParts[i];
            if(p==null)throw new IllegalStateException("Missing reflection object "+i);
            if(!p.hidden&&!(i==2&&bottleGone)&&!(i==4&&pencilGone))rayVisibility|=1<<i;
            poseInverse.set(p.now).invert();
            poseInverse.m30(poseInverse.m30()/U).m31(poseInverse.m31()/U).m32(poseInverse.m32()/U);
            poseInverse.get(i*16,transforms);
        }
        Matrix4f toy=rayParts[1].now,bottle=rayParts[2].now;
        toy.transformPosition(beadAt.set(.04123f,.24198f,.05781f)).div(U);
        toy.transformPosition(plushA.set(.022f,.114f,0f)).div(U);
        toy.transformPosition(plushB.set(.032f,.223f,.007f)).div(U);
        bottle.transformPosition(shaftA.zero()).div(U);
        bottle.transformPosition(shaftB.set(0,.3f*U,0)).div(U);
        bottle.transformPosition(glassAt.set(0,.162f*U,0)).div(U);
        rayParts[3].now.transformPosition(doorMid.set(-.55f*U,1.f*U,0)).div(U);
        bottlePresent=(rayVisibility&4)!=0;
        centres.clear();centres.put(beadAt.x).put(beadAt.y).put(beadAt.z);
        centres.put(glassAt.x).put(glassAt.y).put(glassAt.z);
        centres.put(-1.52f).put(1.178f).put(4.03f).flip();
        heroLinks.clear();heroBoxes.clear();
        for(int h=0;h<HEROES;h++){
            int count=standInsShown||actorMotion!=null?heroCount[h]:0;
            float ax=1e4f,ay=ax,az=ax,bx=-ax,by=-ax,bz=-ax;
            for(int j=0;j<CAPSULES;j++){
                int c=(h*CAPSULES+j)*CAPSULE;
                float r=j<count?heroCaps[c+6]/U:0;
                for(int l=0;l<2;l++){
                    float a=heroCaps[c+3*l]/U,b=heroCaps[c+3*l+1]/U,d=heroCaps[c+3*l+2]/U;
                    heroLinks.put(a).put(b).put(d).put(r);
                    if(r>0){
                        ax=Math.min(ax,a-r);ay=Math.min(ay,b-r);az=Math.min(az,d-r);
                        bx=Math.max(bx,a+r);by=Math.max(by,b+r);bz=Math.max(bz,d+r);
                    }
                }
            }
            float x=bx-ax,y=by-ay,z=bz-az;
            heroBoxes.put(.5f*(ax+bx)).put(.5f*(ay+by)).put(.5f*(az+bz)).put(count==0?0:.5f*(float)Math.sqrt(x*x+y*y+z*z));
        }
        heroLinks.flip();heroBoxes.flip();
    }

    private static void triple(Program p,String key,Vector3f v){glUniform3f(p.u(key),v.x,v.y,v.z);}
    private static void feed(Program p,int i,int image,String slot){
        glActiveTexture(GL_TEXTURE0+i);glBindTexture(GL_TEXTURE_2D,image);glUniform1i(p.u(slot),i);
    }
    private void probes(Program p){
        glUniform3fv(p.u("uOrigins"),activeIV()?originsIV:centres);
        triple(p,"uBody",plushA);triple(p,"uHead",plushB);
        triple(p,"uBase3",shaftA);triple(p,"uTip3",shaftB);
        glUniform1i(p.u("uPresent"),rayVisibility);
        glUniform1f(p.u("uFlame3"),radiance[0]/.474f);
        glUniform1f(p.u("uFest3"),cycle()?wirePowerV:garlandNow);
        glUniform1i(p.u("uFlags3"),lighting);
    }
    private void passInfo(Program p,float time,float gust){
        glUseProgram(p.id);stageLights(p);stormTime(p,time,gust);probes(p);
        feed(p,9,shadowNow,"uShadow3");
        uniform(p.u("uLight3"),lightMatrix);
        glUniform4fv(p.u("uActors"),heroBoxes);
        triple(p,"uDoor3",doorMid);
    }
    private void rayPasses(float time,float gust){
        rayObjects();
        glDisable(GL_BLEND);glDisable(GL_DEPTH_TEST);glBindVertexArray(noMeshVao);
        if((lighting&TRANSFER)!=0){
            glBindFramebuffer(GL_FRAMEBUFFER,radioFbo);
            glViewport(0,0,64,576);
            passInfo(sendIII,time,gust);feed(sendIII,13,linksIII,"uPaths");
            glDrawArrays(GL_TRIANGLES,0,3);
        }
        mark("radiance");
        raysVisible=0;
        if((lighting&(REALTIME|OPTICS))!=0){
            // Only shoot the six faces that belong to an object in view.
            if(viewProj.testSphere(beadAt.x*U,beadAt.y*U,beadAt.z*U,.19f*U))raysVisible|=1;
            if(bottlePresent&&viewProj.testSphere(glassAt.x*U,glassAt.y*U,glassAt.z*U,.28f*U))raysVisible|=2;
            if(raysVisible!=0){
                glBindFramebuffer(GL_FRAMEBUFFER,rayFbo);
                passInfo(traceIII,time,gust);feed(traceIII,13,nodesIII,"uTree");
                glUniformMatrix4fv(traceIII.u("uInvObject"),false,transforms);
                glUniform4fv(traceIII.u("uCaps"),heroLinks);
                glActiveTexture(GL_TEXTURE0+10);glBindTexture(GL_TEXTURE_2D_ARRAY,captures);
                glUniform1i(traceIII.u("uOriginal"),10);
                for(int j=0;j<3;j++)if((raysVisible&(1<<j))!=0){
                    glViewport(0,FACE_R*j,6*FACE_R,FACE_R);glUniform1i(traceIII.u("uLayer"),j);
                    glDrawArrays(GL_TRIANGLES,0,3);
                }
                bindTexture(13,rayColor);glGenerateMipmap(GL_TEXTURE_2D);
            }
        }
        mark("tracing");
        if((lighting&OPTICS)!=0){
            glBindFramebuffer(GL_FRAMEBUFFER,causticFbo);glViewport(0,0,CAUSTIC_R*2,CAUSTIC_R);
            glClearBufferfv(GL_COLOR,0,clearDark);
            glUseProgram(prismIII.id);stormTime(prismIII,time,gust);probes(prismIII);
            glUniform3f(prismIII.u("uOil3"),positions[0],positions[1],positions[2]);
            glEnable(GL_BLEND);glBlendFunc(GL_ONE,GL_ONE);
            glDrawArrays(GL_POINTS,0,128*128); // window through the bottle
            glDisable(GL_BLEND);
        }
        mark("caustic");
        glEnable(GL_DEPTH_TEST);glDepthFunc(GL_LESS);glDepthMask(true);
    }
    private void rayRoom(Program p){
        feed(p,0,radianceIII,"uLiveLight");feed(p,1,rayColor,"uMirror3");
        feed(p,8,softDepth,"uDiskDepth");feed(p,13,caustic,"uCaustic");
        glUniform3fv(p.u("uOrigins"),centres);
        glUniform1i(p.u("uSeen3"),raysVisible);
        glUniform1i(p.u("uArea3"),0);
        feed(p,14,softDepth,"uPenumbra");
        glBindSampler(14,pointComparison);
    }
    private void mistInputs(){
        glUniform4f(pAir.u("uEmber3"),emberNow[0]*1.22f,emberNow[1]*1.22f,emberNow[2]*1.22f,emberNow[3]);
        glUniform1f(pAir.u("uOpen3"),life.doorLetsIn(lastTime,winter()?windVI.source:gustAt(lastTime)));
    }

    private int calmMotion(int shown,float dt){
        if((lighting&STEADY)==0){previousMode=-1;return shown;}
        if(lightHistory[0]==0){
            glActiveTexture(GL_TEXTURE0+13);
            for(int i=0;i<2;i++){
                lightHistory[i]=target(GL_RGBA16F,width,height,GL_RGBA,GL_FLOAT,GL_LINEAR);
                historyFbo[i]=colorFbo(lightHistory[i]);
                glClearBufferfv(GL_COLOR,0,clearDark);
            }
        }
        float turn=prevProjection.m23()*viewProj.m23()+prevProjection.m03()*viewProj.m03()+prevProjection.m13()*viewProj.m13();
        boolean valid=!jumpV&&dt>0&&previousMode==lighting&&priorEye.distanceSquared(eye)<.48f&&turn>.86f&&
            Math.abs(oldFov-proj.m11())<.29f&&Math.abs(oldG-garlandNow)<.065f;
        int next=1-historyIndex;
        glBindFramebuffer(GL_FRAMEBUFFER,historyFbo[next]);glViewport(0,0,width,height);
        glDisable(GL_DEPTH_TEST);glDisable(GL_BLEND);
        glUseProgram(reduceIII.id);
        feed(reduceIII,8,shown,"uNow");feed(reduceIII,9,lightHistory[historyIndex],"uPrevious");feed(reduceIII,11,depthTex,"uDepth");
        uniform(reduceIII.u("uInverse"),invViewProj);uniform(reduceIII.u("uOld"),prevProjection);
        glUniform2f(reduceIII.u("uStep"),1f/width,1f/height);
        glUniform1f(reduceIII.u("uBlend"),valid?(float)Math.exp(-dt*12.7f):0);
        glBindVertexArray(noMeshVao);glDrawArrays(GL_TRIANGLES,0,3);
        prevProjection.set(viewProj);priorEye.set(eye);oldG=garlandNow;oldFov=proj.m11();
        previousMode=lighting;historyIndex=next;mark("steady");
        return lightHistory[next];
    }
    private void dropHistory(){
        for(int i=0;i<2;i++){
            if(historyFbo[i]!=0)glDeleteFramebuffers(historyFbo[i]);
            if(lightHistory[i]!=0)glDeleteTextures(lightHistory[i]);
            lightHistory[i]=historyFbo[i]=0;
        }
        previousMode=-1;
    }
    private void rayRelease(){
        if(toneI!=null)pTone=toneI;
        dropHistory();
        if(rootsVao!=0)glDeleteVertexArrays(rootsVao);
        if(toyVertices!=0)glDeleteTextures(toyVertices);
        rootsVao=toyVertices=rootCount=0;
        for(Program p:new Program[]{strands,roomIII,airIII,puffIII,finalIII,toneIII,reduceIII,traceIII,sendIII,prismIII})
            if(p!=null)glDeleteProgram(p.id);
        for(int id:new int[]{nodesIII,linksIII,radianceIII,rayColor,softDepth,caustic})if(id!=0)glDeleteTextures(id);
        for(int id:new int[]{radioFbo,rayFbo,causticFbo})if(id!=0)glDeleteFramebuffers(id);
    }
// The toy is deformed by the inspection animation. Keep the roots on
// those exact triangles, including the squeezed side, via the live vertex buffer.
    private int rootsVao,rootCount,toyVertices;
    private void combToy(Part part){
        java.util.Random random=new java.util.Random(0xB4D5637);
        float[] v=part.data;
        FloatBuffer roots=staging.floats(7*128000);
        for(int i=0;i<part.indexCount;i+=3){
            int a=part.indices[i]*STRIDE,b=part.indices[i+1]*STRIDE,c=part.indices[i+2]*STRIDE;
            if(part.finish!=null&&part.finish[a/STRIDE]!=8)continue;
            float x=v[b]-v[a],y=v[b+1]-v[a+1],z=v[b+2]-v[a+2];
            float dx=v[c]-v[a],dy=v[c+1]-v[a+1],dz=v[c+2]-v[a+2];
            float ax=y*dz-z*dy,ay=z*dx-x*dz,az=x*dy-y*dx;
            float area=.5f*(float)Math.sqrt(ax*ax+ay*ay+az*az);
            int count=(int)(area*216000f+random.nextFloat());
            for(int j=0;j<count;j++){
                float s=(float)Math.sqrt(random.nextFloat()),w=1f-s,t=random.nextFloat()*s,r=s-t;
                float px=2048f*(v[a+6]*w+v[b+6]*t+v[c+6]*r);
                float py=4096f*(v[a+7]*w+v[b+7]*t+v[c+7]*r);
                if(px>1436&&Math.abs(py-1878)<58)continue;
                if(roots.remaining()<7)throw new IllegalStateException("Exceeded fibre budget");
                roots.put(a/STRIDE).put(b/STRIDE).put(c/STRIDE).put(w).put(t).put(r).put(random.nextFloat());
            }
        }
        roots.flip();rootCount=roots.remaining()/7;
        if(rootCount==0)throw new IllegalStateException("No plush roots");
        rootsVao=glGenVertexArrays();
        glBindVertexArray(rootsVao);
        int id=glGenBuffers();allBuffers.add(id);
        glBindBuffer(GL_ARRAY_BUFFER,id);
        glBufferData(GL_ARRAY_BUFFER,roots,GL_STATIC_DRAW);
        for(int i=0;i<2;i++){
            glEnableVertexAttribArray(i);
            glVertexAttribPointer(i,i==0?3:4,GL_FLOAT,false,28,i*12L);
            glVertexAttribDivisor(i,1);
        }
        toyVertices=glGenTextures();
        glActiveTexture(GL_TEXTURE0+13);
        glBindTexture(GL_TEXTURE_BUFFER,toyVertices);
        glTexBuffer(GL_TEXTURE_BUFFER,GL_RGBA32F,part.vbo);
        glBindTexture(GL_TEXTURE_BUFFER,0);
    }
    private void drawNap(){
        Part p=rayParts[1];
        if(p==null||p.hidden||rootCount<1||(raysVisible&1)==0)return;
        float metres=eye.distance(beadAt.x*U,beadAt.y*U,beadAt.z*U)/U;
        float density=.5f*proj.m11()*height/Math.max(.05f,metres);
        if(density<345)return;
        Program s=(activeIV()&&optionIV(TOY))?strandIV:strands;
        glUseProgram(s.id);
        uniform(s.u("uViewProj"),viewProj);uniform(s.u("uModel"),p.now);
        uniform3(s.u("uNormalMat"),p.normalNow);
        triple(s,"uEye",eye);
        glUniform2f(s.u("uSize"),width,height);
        glUniform3f(s.u("uWick"),positions[0],positions[1],positions[2]);
        glUniform1f(s.u("uLight"),radiance[0]/.474f);
        glUniform1f(s.u("uDensity"),density);
        if(s==strandIV)glUniform1f(s.u("uWire"),cycle()?wirePowerV:garlandNow);
        feed(s,12,p.textureId,"uPaint");
        glActiveTexture(GL_TEXTURE0+13);glBindTexture(GL_TEXTURE_BUFFER,toyVertices);
        glUniform1i(s.u("uToy"),13);
        glEnable(GL_BLEND);
        glBlendFuncSeparate(GL_SRC_ALPHA,GL_ONE_MINUS_SRC_ALPHA,GL_ZERO,GL_ONE);
        glDepthMask(false);
        glBindVertexArray(rootsVao);
        glDrawArraysInstanced(GL_TRIANGLE_STRIP,0,4,rootCount);
        glDepthMask(true);glDisable(GL_BLEND);glBindTexture(GL_TEXTURE_BUFFER,0);
        mark("fibres");
    }

// Winter bar IV. Separate rendering route; do not mutate any program used by I-III.
    private static final int FOURTH=8388608,FULL_IV=ALL_RAYS|FOURTH;
    private static final int RELAY=1,CONTACTS=2,OUTSIDE=4,AIRFLOW=8,TOY=16,PATINA=32,
        GLASSWORK=64,SURFACE_RAYS=128,CAMERA_IV=256,REFINE=512;
    private int featuresIV=1023&1023;
    private boolean optionIV(int f){return (featuresIV&f)!=0;}
    private boolean activeIV(){return (lighting&FOURTH)!=0;}
    private Program roomIV,probeIV,relayIV,sourceIV,skyIV,airIV,motesIV,puffIV,glassIV,
        strandIV,prismIV,gatherProgram,lensIV,lensBase,finalIV,toneIV,discIV,filterIV,glareIV,glareBase;
    private String fileIV(String file)throws IOException{
        return winterFiles.text("true",file)+"\n";
    }
    private static String patchIV(String text,String old,String addition){
        int at=text.indexOf(old);
        if(at<0||at!=text.lastIndexOf(old))throw new IllegalStateException("IV shader changed: "+old);
        return text.substring(0,at)+addition+text.substring(at+old.length());
    }
    private Program installIV(String name,String vert,String frag) {
        shaderText.put(name+".frag",frag);
        return program(vert,name+".frag");
    }
    private Program vertexIV(String name,String body,String frag) {
        shaderText.put(name+".vert",body);
        return program(name+".vert",frag);
    }
    // A tile of the shader's own noise. Evaluate the four random corners
    // once, then use a smooth hardware interpolation at the required scale.
    private int grainTileIV;
    private Program grainShaderIV;
    private void prepareGrainIV(){
        String body="#version 330 core\nout vec4 fragColor;\n"+
            "float lattice(vec2 p){vec3 q=fract(p.xyx*vec3(.1031,.103,.0973));"+
            "q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}"+
            "void main(){float v=lattice(floor(gl_FragCoord.xy)-512.);fragColor=vec4(v,0.,0.,1.);}";
        grainShaderIV=installIV("grain4","quad.vert",body);
    }
    private void bakeGrainIV(){
        Program prog=grainShaderIV;
        glActiveTexture(GL_TEXTURE0+15);
        grainTileIV=target(GL_R16F,1024,1024,GL_RED,GL_FLOAT,GL_LINEAR);
        glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_WRAP_S,GL_REPEAT);
        glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_WRAP_T,GL_REPEAT);
        int target=colorFbo(grainTileIV);
        glViewport(0,0,1024,1024);glUseProgram(prog.id);
        glDrawArrays(GL_TRIANGLES,0,3);
        glBindFramebuffer(GL_FRAMEBUFFER,0);
        glDeleteFramebuffers(target);glDeleteProgram(prog.id);grainShaderIV=null;
    }
    private static String tileFilterIV(String s){
        String helper="uniform sampler2D uGrainIV;\n"+
            "float tableIV(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);"+
            "return textureLod(uGrainIV,(i+f+512.5)/1024.,0.).r;}\n";
        int pos=s.indexOf("float field4(vec2 v){");
        int end=s.indexOf("float waterIV(",pos);
        s=s.substring(0,pos)+helper+"float field4(vec2 v){return tableIV(v);}\n"+s.substring(end);
        pos=s.indexOf("float fibreNoise(vec2 p){");end=s.indexOf("void relief(",pos);
        return s.substring(0,pos)+"float fibreNoise(vec2 p){return tableIV(p);}\n"+s.substring(end);
    }
    private String buildRoomIV(String weather)throws IOException{
        String room=patchIV(shaderText.get("rays.frag"),stormFile("weather.glsl"),weather);
        room=patchIV(room,"uniform vec3 uOrigins[3];","uniform vec3 uOrigins[4];");
        room=patchIV(room,"vec2(6.,3.);","vec2(6.,4.);");
        room=patchIV(room,"vec3 here=layer==0?", "int which=layer==3?0:layer;\n    vec3 here=which==0?");
        room=patchIV(room,"vec3 uv=captureUV(r,layer);","vec3 uv=captureUV(r,which);");
        room=patchIV(room,"uv=captureUV(r*depth+offset,layer);","uv=captureUV(r*depth+offset,which);");
        room=patchIV(room,"vec3 reflected=environment(p,r,0,1.77);",fileIV("beads.glsl"));
        room=patchIV(room,"return paint*.073 +","return paint*.073 + eyeWear +");
        String exterior="street(metres, normal, albedo, length(toEye) * 1.22) * outdoorVeil(metres)";
        room=patchIV(room,exterior,"(iv(4)?bankIV(uEye*1.22,-normalize(toEye),"+exterior+",-metres.z):"+exterior+")");
        String material=fileIV("yard.glsl")+fileIV("materials.glsl");
        room=patchIV(room,"float wind=shaftPower(metres);",
             "vec4 wear4=finishIV(finish,albedo,metres,normal,view,footprint);\n    float wind=shaftPower(metres);");
        room=patchIV(room,"light+=min(vec3(.177),field.rgb*vec3(3.71,3.38,3.19));",
             "light+=min(vec3(.226),field.rgb*vec3(4.09,3.59,3.46));");
        room=patchIV(room,"light+=incident*nl;",
             "if(iv(1)&&i==0&&metres.z>-.88){\n"+
             "  float far4=smoothstep(1.71,6.52,d2)*(1.-smoothstep(3.31,4.2,metres.z));\n"+
             "  incident*=mix(vec3(1.),vec3(1.38,1.21,1.09),far4);\n"+
             "}\n light+=incident*nl;");
        room=patchIV(room,"vec3 result=(albedo*light+shine)*occ+albedo*uEmit;",
             fileIV("finish.glsl")+"\n    vec3 result=(albedo*light+shine)*occ+albedo*uEmit;");
        // Values 1..14 / 128 fit under the original 0.125 outdoor/hero tag.
        room=patchIV(room,"fragColor=vec4(max(vec3(0.),result),0.);",
             "fragColor=vec4(max(vec3(0.),result),float(mediumIV(vFinish,metres,normal))/128.);");
        room=patchIV(room,"vec3 passGlass(vec3 p,vec3 v,vec3 n,vec3 axis,vec3 origin,float lod,int layer,float eta,float wall){",
             "vec3 throughIV(vec3 p,vec3 v,vec3 n,vec3 axis,vec3 origin,float lod,int layer,float eta,float wall,float index4){");
        int a=room.indexOf("vec3 throughIV("), b=room.indexOf("vec3 glassSurface(",a);
        String shell=room.substring(a,b).replace("1.507","index4");
        room=room.substring(0,a)+shell+fileIV("crystal.glsl")+room.substring(b);
        room=patchIV(room,"color=throughGuard(color,rel,nearRay,1.);",
             "if(iv(64))color=chimneyIV(color,rel,pane,toEye,highlights);\n    color=throughGuard(color,rel,nearRay,1.);");
        room=patchIV(room,"float gust=uWeather.y;","float gust=iv(8)?uDraftOil:uWeather.y;");
        room=patchIV(room,"return glaze*1.24+glint+body*","if(iv(64))glaze=agedBottle(glaze,p,n,v,h,rim);\n        return glaze*1.24+glint+body*");
        room=patchIV(room,"void main()",material+"\nvoid main()");
        return tileFilterIV(room);
    }
    private void initIV(){
        lensBase=pDof;glareBase=pBloomDown;prepareGrainIV();
        try{
            String hdr="#version 330 core\nin vec2 vUv;\nout vec4 fragColor;\n";
            String cold=fileIV("front.glsl");
            String weather=stormFile("weather.glsl")+cold;
            String section=shaderFile("lights.glsl")+rayFile("shared.glsl").replace("uOrigins[3]","uOrigins[4]");
            String common=hdr+weather+section;
            String trace=rayFile("trace.glsl");
            String kernel=trace.substring(0,trace.indexOf("void main()"));
            String prism=rayFile("lightpath.glsl");
            String first=rayFile("transfer.glsl");
            int start=first.indexOf("        if(nearBar||"),end=first.indexOf("        vec3 colour=",start);
            first=first.substring(0,start)+fileIV("blockers.glsl")+first.substring(end);
            first=patchIV(first,"(.110,.123,.14)+vec3(.19,.084,.024)*uFlame3",
                "(.093,.113,.139)+vec3(.146,.058,.018)*uFlame3");
            first=patchIV(first,"float crosses(","uniform mat4 uInvObject[8];\nfloat crosses(");
            sourceIV=installIV("paths4","quad.vert",common+first);
            relayIV=installIV("relay4","quad.vert",common+fileIV("relay.glsl"));
            trace=patchIV(trace,"i==1&&uLayer==0","i==1&&(uLayer==0||uLayer==3)");
            trace=patchIV(trace,"float(6*uLayer+face)","float(6*(uLayer==3?0:uLayer)+face)");
            probeIV=installIV("probes4","quad.vert",common+trace);
            gatherProgram=installIV("gather4","quad.vert",common+kernel+fileIV("paths.glsl"));
            roomIV=installIV("room4","storm.vert",buildRoomIV(weather));
            prism=patchIV(prism,"float density=mix(1.411,1.086,smoothstep(.147,.163,h));",fileIV("focus.glsl"));
            prism=patchIV(prism,"float rearSlope=.372*", "float rearSlope=(iv(64)?.401:.372)*");
            prism=patchIV(prism,"gl_PointSize=8.75;", "gl_PointSize=iv(64)?6.82:8.75;");
            prism=patchIV(prism,"gl_PointSize=7.6;", "gl_PointSize=iv(64)?6.4:7.6;");
            prismIV=vertexIV("prism4","#version 330 core\n"+weather+prism,"lightpath.frag");
            String fs=shaderText.get("winter.frag");
            skyIV=installIV("winter4","quad.vert",fs.substring(0,fs.indexOf("void main()"))+cold+fileIV("yard.glsl")+fileIV("winter.glsl"));
            String mist=patchIV(shaderText.get("volume.frag"),stormFile("weather.glsl"),weather);
            mist=patchIV(mist,"vec3 q=p;\n    q.z-=advance;","vec3 q=p-windIV(p)*.93;\n    q.z-=advance;");
            mist=patchIV(mist,"a.xz-=a.y*(shift+vec2(.124,.186)*uGust);",
                    "a.xz-=a.y*(shift+vec2(.124,.186)*uGust+windIV(p).xz*1.63);");
            mist=patchIV(mist,"float veil=shaftPower(metres);",
                    "float veil=shaftPower(metres);\n        caught+=1.46*length(windIV(metres))*exp(-1.1*max(0.,metres.y));");
            airIV=installIV("air4","quad.vert",mist);
            String dust=patchIV(shaderText.get("crystals.vert"),stormFile("weather.glsl"),weather);
            dust=patchIV(dust,"gl_Position=uViewProj*vec4(p,1.);",fileIV("loft.glsl")+"\n    gl_Position=uViewProj*vec4(p,1.);");
            dust=patchIV(dust,"vBright=.55+", "vBright=.55+.47*loft+");
            motesIV=vertexIV("dust4",dust,"dust.frag");
            String smoke=patchIV(shaderText.get("haze.vert"),stormFile("weather.glsl"),weather);
            smoke=patchIV(smoke,"vec3 corner=aPlace.xyz+bend+curl+","vec3 corner=aPlace.xyz+bend+curl+windIV(a)*(.11+.74*rising)+");
            puffIV=vertexIV("smoke4",smoke,"puff.frag");
            String frost=patchIV(shaderText.get("panes.frag"),"void main()",fileIV("ice.glsl")+"\nvoid main()");
            frost=patchIV(frost,"fragColor=vec4(tex.rgb*vTint.rgb+glint,min(1.,tex.a+.12*shiny));",
                 "fragColor=iceIV(vec4(tex.rgb*vTint.rgb+glint,min(1.,tex.a+.12*shiny)),vWorld*1.22,n,v);");
            glassIV=installIV("window4","surface.vert",frost);
            String fibre=rayFile("nap.vert");
            fibre=patchIV(fibre,"uniform float uDensity,uLight;","uniform float uDensity,uLight,uWire;");
            start=fibre.indexOf("    vec3 tip=");end=fibre.indexOf("    vec4 foot=",start);
            fibre=fibre.substring(0,start)+fileIV("comb.glsl")+fibre.substring(end);
            fibre=patchIV(fibre,"vEnergy*=.65+.65*strand;",fileIV("tuft.glsl"));
            fibre=patchIV(fibre,"vOpacity=smoothstep(345.,990.,uDensity)", "vOpacity=mix(.16,1.08,smoothstep(.37,.99,bulk))*smoothstep(345.,990.,uDensity)");
            strandIV=vertexIV("pile4",fibre,"nap.frag");
            String tone=rayFile("tone.frag");
            tone=patchIV(tone,"void main()",fileIV("resolve.glsl")+"\nvoid main()");
            tone=patchIV(tone,"vec3 air = texture(uAir, vUv).rgb;","col=resolveIV(col);\n    vec3 air = texture(uAir, vUv).rgb;");
            toneIV=installIV("tone4","quad.vert",tone);
            String lens=shaderText.get("dof.frag");
            lensIV=installIV("lens4","quad.vert",lens.substring(0,lens.indexOf("void main()"))+fileIV("lens.glsl"));
            shaderText.put("glints4.vert",fileIV("disc.vert"));
            discIV=installIV("glints4","glints4.vert",fileIV("disc.frag"));
            smoothRay=installIV("smoothRay","quad.vert",studyText("ray_filter.glsl"));
            filterIV=installIV("prefilter4","quad.vert",fileIV("prefilter.frag"));
            String glow=shaderText.get("bloom_down.frag");
            start=glow.indexOf("float l = dot(col,");end=glow.indexOf("}",start);
            glareIV=installIV("bright4","quad.vert",glow.substring(0,start)+fileIV("bright.glsl")+glow.substring(end));
            String paper=rayFile("print.frag");
            finalIV=installIV("negative4","quad.vert",paper.substring(0,paper.indexOf("void main()"))+fileIV("film.glsl"));
        }catch(IOException e){throw new IllegalStateException("Fourth study",e);}
        glActiveTexture(GL_TEXTURE0+13);
        secondField=target(GL_RGBA16F,64,576,GL_RGBA,GL_FLOAT,GL_LINEAR);
        secondFbo=colorFbo(secondField);
        sphereMap=target(GL_RGBA16F,6*FACE_R,4*FACE_R,GL_RGBA,GL_FLOAT,GL_LINEAR);
        glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MIN_FILTER,GL_LINEAR_MIPMAP_LINEAR);
        glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MAX_LEVEL,3);
        glGenerateMipmap(GL_TEXTURE_2D);
        sphereFbo=colorFbo(sphereMap);
    }
    private void releaseIV(){
        if(grainShaderIV!=null)glDeleteProgram(grainShaderIV.id);
        if(grainTileIV!=0)glDeleteTextures(grainTileIV);
        if(lensBase!=null)pDof=lensBase;
        if(glareBase!=null)pBloomDown=glareBase;
        resetIV();
        for(Program p:new Program[]{roomIV,probeIV,relayIV,sourceIV,skyIV,airIV,motesIV,puffIV,glassIV,strandIV,
              prismIV,gatherProgram,lensIV,finalIV,toneIV,discIV,filterIV,smoothRay,glareIV})if(p!=null)glDeleteProgram(p.id);
        for(int id:new int[]{secondField,sphereMap})if(id!=0)glDeleteTextures(id);
        for(int id:new int[]{secondFbo,sphereFbo})if(id!=0)glDeleteFramebuffers(id);
    }
    private java.util.Random takeIV;
    // Called only by the offline image/film exporter. The window uses the
    // normal animation timing. Don't accumulate a random first-frame needle.
    public void startTakeIV(){
        needleNow=needleTarget;
        takeIV=new java.util.Random(0x42BA4L);
    }
    private float cueIV(){
        return takeIV==null?(float)Math.random():takeIV.nextFloat();
    }
    // Record the inputs to each shot, not lighting output. Called only during movie export.
    public void writeTakeIV(java.io.DataOutputStream out,float[] scratch)throws IOException{
        out.writeFloat(needleNow);out.writeFloat(fanTurn);out.writeFloat(garlandNow);
        out.writeInt(pagesTurned);out.writeInt(pencilFalls);
        out.writeInt(moving.size());
        for(int i=0;i<moving.size();i++){
            Part p=moving.get(i);
            out.writeInt(p.moves);out.writeFloat(p.pageAngle);out.writeFloat(p.pageLag);
            out.writeFloat(p.lift);out.writeFloat(p.phase);
            p.now.get(scratch);
            for(float component:scratch)out.writeFloat(component);
        }
    }

    // Delayed air from the actual door. A sample spans 0.25 s or about 92 cm.
    // Keep this short queue running even when I-III are on screen. No calls back into gameplay.
    private final float[] waveIV=new float[16];
    private final FloatBuffer wavesIV=BufferUtils.createFloatBuffer(16);
    private float sampleAtIV=-100f, lastWindIV=-1f, oldInputIV, delayIV, windOilIV, driveIV;
    private void updateWaveIV(float time,float gust,float door){
        float impulse=door*(.18f+.82f*gust)+gust*.17f;
        if(time<lastWindIV||time-lastWindIV>1.1f||sampleAtIV<0){
            java.util.Arrays.fill(waveIV,impulse);sampleAtIV=time;
            oldInputIV=impulse;
        }
        while(sampleAtIV+.25f<=time){
            sampleAtIV+=.25f;
            System.arraycopy(waveIV,0,waveIV,1,15);
            float k=Math.min(1f,(sampleAtIV-lastWindIV)/Math.max(.00001f,time-lastWindIV));
            waveIV[0]=oldInputIV+(impulse-oldInputIV)*Math.max(0,k);
        }
        delayIV=(time-sampleAtIV)*4f;
        lastWindIV=time;oldInputIV=impulse;
        wavesIV.clear();wavesIV.put(waveIV).flip();
        // Distance from the doorway to the wick, with the same damping as windIV().
        float age=13.17f/.92f-delayIV;
        int at=(int)age;
        driveIV=(waveIV[at]+(waveIV[at+1]-waveIV[at])*(age-at))*.395f;
        windOilIV=.21f*gust+driveIV*1.93f;
        if(winter()){
            driveIV=.31f*windVI.at(3.96f)+.095f*windVI.surge(3.96f);
            windOilIV=driveIV*2.39f;
        }
    }
    private float windOnFlame(float k){
        float rel=1.f-.78f*wickDown;
        float shift=rel*(windOilIV-(winter()?windVI.at(3.96f):gustAt(lastTime)));
        positions[0]-=.013f*driveIV*rel+.0069f*shift;
        positions[1]-=.006f*shift+.002f*driveIV;
        positions[2]+=.0185f*driveIV*rel+.003f*shift;
        return k*(1.f-.142f*driveIV+.029f*shift*(float)Math.sin(lastTime*9.3f));
    }
    private void climateIV(Program p){
        glUniform1i(p.u("uPlan"),featuresIV);
        glUniform1fv(p.u("uWave"),wavesIV);
        glUniform2f(p.u("uEntry"),delayIV,oldInputIV);
        glUniform1f(p.u("uDraftOil"),windOilIV);
    }
    private int secondField,secondFbo,sphereMap,sphereFbo;
    private final Vector3f leftIV=new Vector3f(),rightIV=new Vector3f(),oldLeftIV=new Vector3f(),oldTipIV=new Vector3f(),
            centreScreenIV=new Vector3f(),oldCameraIV=new Vector3f();
    private final FloatBuffer originsIV=BufferUtils.createFloatBuffer(12);
    private int[] beadOffsets;
    private float[] restButtons;
    private final int[] beadCounts=new int[2];
    private void binocularIV(){
        // Index only the two actual buttons. Their centres follow the live, squeezable velvet.
        Part p=rayParts[1];
        if(beadOffsets==null){
            float[] a=restButtons;beadOffsets=new int[p.size/STRIDE];
            for(int j=0;j<p.size;j+=STRIDE){
                if(Math.abs(a[j+6]*2048f-1490f)>=50f||Math.abs(a[j+7]*4096f-1878f)>=56f)continue;
                int side=a[j]<.041f?0:1;
                beadOffsets[side==0?beadCounts[0]++:beadOffsets.length-1-beadCounts[1]++]=j;
            }
            if(beadCounts[0]<6||beadCounts[1]<6)throw new IllegalStateException("Missing plush buttons");
        }
        float[] data=grip==null?restButtons:grip.vertices[0];
        for(int b=0;b<2;b++){
            float x=1e3f,y=x,z=x,r=-x,s=r,t=r;
            for(int j=0;j<beadCounts[b];j++){
                int k=beadOffsets[b==0?j:beadOffsets.length-j-1];
                x=Math.min(x,data[k]);y=Math.min(y,data[k+1]);z=Math.min(z,data[k+2]);
                r=Math.max(r,data[k]);s=Math.max(s,data[k+1]);t=Math.max(t,data[k+2]);
            }
            p.now.transformPosition((b==0?leftIV:rightIV).set(.5f*(r+x),.5f*(s+y),.5f*(t+z))).div(U);
        }
        originsIV.clear();
        if(optionIV(TOY))originsIV.put(leftIV.x).put(leftIV.y).put(leftIV.z);
        else originsIV.put(beadAt.x).put(beadAt.y).put(beadAt.z);
        for(int i=3;i<9;i++)originsIV.put(centres.get(i));
        originsIV.put(rightIV.x).put(rightIV.y).put(rightIV.z).flip();
    }

    private float timeIV=-1f, lightIV, prevWickIV, openingIV;
    private int seenIV,maskIV,oldFeaturesIV=-1,stateIV,ageIV,phaseIV,workIV;
    private int motionIV;
    private final Vector3f penIV=new Vector3f(),oldPenIV=new Vector3f();
    private boolean cutIV,movingIV,objectIV;
    private final Matrix4f prevMatrixIV=new Matrix4f();
    private void selectIV(float t,float dt,float gust){
        updateWaveIV(t,gust,life.doorLetsIn(t,gust));
        pDof=lensBase;pBloomDown=glareBase;
        if(!activeIV()){maskIV=0;seenIV=0;timeIV=-1;return;}
        pRoom=roomIV;pTone=toneIV;
        if(optionIV(OUTSIDE))pSky=skyIV;
        if(optionIV(PATINA))pGlass=glassIV;
        if(optionIV(AIRFLOW)){
            pAir=airIV;pMotes=motesIV;pPuff=puffIV;
        }
        if(optionIV(CAMERA_IV)){pFinal=finalIV;pDof=lensIV;pBloomDown=glareIV;}
        if(cycle()&&pBloomDown==glareIV)pBloomDown=builtMS?brightMS5:brightOne5;
        float deltaIV=t-timeIV;
        float facing=prevMatrixIV.m23()*viewProj.m23()+prevMatrixIV.m03()*viewProj.m03()+prevMatrixIV.m13()*viewProj.m13();
        float shift=eye.distance(oldCameraIV);
        cutIV=jumpV||maskIV!=lighting||oldFeaturesIV!=featuresIV||timeIV<0||deltaIV<0||deltaIV>.24f||
            shift>.18f||facing<.984f||Math.abs(proj.m11()-oldFov)>.09f||Math.abs(lightIV-garlandNow)>.046f||
            Math.abs(prevWickIV-wickDown)>.058f;
        movingIV=cutIV||shift>.00026f||facing<.999998f||Math.abs(proj.m11()-oldFov)>.001f;
        if(cutIV)previousMode=-1;
        ageIV=movingIV?0:Math.min(96,ageIV+1);
        phaseIV=cutIV?0:(phaseIV+1)&255;
        timeIV=t;maskIV=lighting;oldFeaturesIV=featuresIV;
    }
    private void geometryIV(Program pass){
        glUniformMatrix4fv(pass.u("uInvObject"),false,transforms);
        glUniform4fv(pass.u("uCaps"),heroLinks);
    }
    private void passesIV(float time,float gust){
        rayObjects();
        binocularIV();
        float open=life.doorLetsIn(time,gust);
        // Invalidate only the part of the room reached by a moving object.
        rayParts[4].now.getTranslation(penIV).div(U);
        motionIV=rayVisibility^stateIV;
        if(leftIV.distanceSquared(oldLeftIV)>.000003f)motionIV|=2;
        if(shaftB.distanceSquared(oldTipIV)>.000001f)motionIV|=4;
        if(Math.abs(openingIV-open)>.007f)motionIV|=8;
        if(penIV.distanceSquared(oldPenIV)>.000003f)motionIV|=16;
        objectIV=motionIV!=0;
        glDisable(GL_BLEND);glDisable(GL_DEPTH_TEST);glColorMask(true,true,true,true);glBindVertexArray(noMeshVao);
        if(grainTileIV==0)bakeGrainIV();
        if(bounceDueVI){
        glBindFramebuffer(GL_FRAMEBUFFER,radioFbo);
        glViewport(0,0,64,576);
        Program start=optionIV(RELAY)?sourceIV:sendIII;
        passInfo(start,time,gust);feed(start,13,linksIII,"uPaths");
        if(optionIV(RELAY))geometryIV(start);
        glDrawArrays(GL_TRIANGLES,0,3);
        mark("indirect");
        if(optionIV(RELAY)){
            glBindFramebuffer(GL_FRAMEBUFFER,secondFbo);
            passInfo(relayIV,time,gust);
            feed(relayIV,13,linksIII,"uPaths");feed(relayIV,8,radianceIII,"uFirst");
            glDrawArrays(GL_TRIANGLES,0,3);
            mark("relay");
        }
        }
        captureIV(time,gust);
        mark("mirrors");
        glBindFramebuffer(GL_FRAMEBUFFER,causticFbo);glViewport(0,0,CAUSTIC_R*2,CAUSTIC_R);
        glClearBufferfv(GL_COLOR,0,clearDark);
        Program prism=optionIV(GLASSWORK)?prismIV:prismIII;
        glUseProgram(prism.id);stormTime(prism,time,gust);probes(prism);
        glUniform3f(prism.u("uOil3"),positions[0],positions[1],positions[2]);
        glEnable(GL_BLEND);glBlendFunc(GL_ONE,GL_ONE);
        glDrawArrays(GL_POINTS,0,128*128); // window through the bottle
        glDisable(GL_BLEND);
        mark("caustic");
        glEnable(GL_DEPTH_TEST);glDepthFunc(GL_LESS);glDepthMask(true);
    }
    private final float[] captureAtIV={-10,-10,-10,-10};
    private int tracedFacesIV;
    private void captureIV(float time,float gust){
        raysVisible=0;
        if(viewProj.testSphere(beadAt.x*U,beadAt.y*U,beadAt.z*U,.19f*U))raysVisible|=optionIV(TOY)?9:1;
        if(bottlePresent&&viewProj.testSphere(glassAt.x*U,glassAt.y*U,glassAt.z*U,.28f*U))raysVisible|=2;
        int update=0;
        for(int i=0;i<4;i++){
            int flag=1<<i;
            if((raysVisible&flag)==0)continue;
            int k=3*i;
            centreScreenIV.set(originsIV.get(k),originsIV.get(k+1),originsIV.get(k+2)).mul(U);
            float d=eye.distance(centreScreenIV);
            float pixels=(i==0||i==3?.008f:.094f)*height*proj.m11()*U/Math.max(.06f,d);
            float step=pixels>=18?.010f:pixels>=7?.021f:.048f;
            // Each map is in object space. Fresnel response and the narrowest lamp
            // highlights are evaluated against the current eye even on reused frames.
            if(economise())step=Math.max(step,pixels>=36?.023f:pixels>=12?.038f:.084f);
            if(!optionIV(REFINE)||cutIV||refreshVI||(economise()?(motionIV&23)!=0:objectIV)||(seenIV&flag)==0||time-captureAtIV[i]>=step||
                Math.abs(lightIV-garlandNow)>.002f||Math.abs(prevWickIV-wickDown)>.001f){
                update|=flag;captureAtIV[i]=time;
            }
        }
        seenIV=raysVisible;
        tracedFacesIV=6*Integer.bitCount(update);
        if(update==0)return;
        boolean hitsT=tune(MIRRORS)&&(lighting&4194304)!=0;
        Program probeIV=hitsT?replayHitT:this.probeIV;
        if(hitsT)prepareHitsT(update);
        glBindFramebuffer(GL_FRAMEBUFFER,sphereFbo);
        passInfo(probeIV,time,gust);feed(probeIV,13,nodesIII,"uTree");geometryIV(probeIV);
        if(hitsT)feed(probeIV,11,hitMapT,"uFixedHitT");
        glActiveTexture(GL_TEXTURE0+10);glBindTexture(GL_TEXTURE_2D_ARRAY,captures);
        glUniform1i(probeIV.u("uOriginal"),10);
        for(int j=0;j<4;j++)if((update&(1<<j))!=0){
            glViewport(0,FACE_R*j,6*FACE_R,FACE_R);glUniform1i(probeIV.u("uLayer"),j);
            glDrawArrays(GL_TRIANGLES,0,3);
        }
        bindTexture(13,sphereMap);glGenerateMipmap(GL_TEXTURE_2D);
    }
    private void bindingsIV(){
        Program p=pRoom;
        feed(p,15,grainTileIV,"uGrainIV");
        feed(p,0,optionIV(RELAY)?secondField:radianceIII,"uLiveLight");feed(p,1,sphereMap,"uMirror3");
        feed(p,8,softDepth,"uDiskDepth");feed(p,13,caustic,"uCaustic");
        glUniform3fv(p.u("uOrigins"),originsIV);
        glUniform1i(p.u("uSeen3"),raysVisible);
        glUniform1i(p.u("uArea3"),0);
        feed(p,14,softDepth,"uPenumbra");glBindSampler(14,pointComparison);
    }
    private final int[] resultIV=new int[2], guideIV=new int[2], surfaceFboIV=new int[2];
    private Program smoothRay;
    private final int[] rayTex=new int[2],rayFboIV=new int[2];
    private int rwIV,rhIV,indexIV;
    private void makeIV(){
        if(resultIV[0]!=0)return;
        glActiveTexture(GL_TEXTURE0+13);
        float scale=Math.min(.32f,Math.min(422f/width,248f/height));
        rwIV=Math.max(1,Math.round(scale*width));rhIV=Math.max(1,Math.round(scale*height));
        for(int k=0;k<2;k++){
            rayTex[k]=target(GL_RGBA16F,rwIV,rhIV,GL_RGBA,GL_FLOAT,GL_LINEAR);
            rayFboIV[k]=colorFbo(rayTex[k]);
            resultIV[k]=target(GL_RGBA16F,rwIV,rhIV,GL_RGBA,GL_FLOAT,GL_LINEAR);
            surfaceFboIV[k]=colorFbo(resultIV[k]);
            guideIV[k]=target(GL_RGBA16F,rwIV,rhIV,GL_RGBA,GL_FLOAT,GL_NEAREST);
            glFramebufferTexture2D(GL_FRAMEBUFFER,GL_COLOR_ATTACHMENT1,GL_TEXTURE_2D,guideIV[k],0);
            glDrawBuffers(new int[]{GL_COLOR_ATTACHMENT0,GL_COLOR_ATTACHMENT1});
            check("IV tracing");
            glClearBufferfv(GL_COLOR,0,clearDark);glClearBufferfv(GL_COLOR,1,clearDark);
        }
        cutIV=true;ageIV=0;
    }
    private void gatherIV(float t,float gust){
        makeIV();
        workIV=!optionIV(REFINE)?0:cutIV?1:movingIV?2:ageIV<5?3:4;
        glDisable(GL_BLEND);glDisable(GL_DEPTH_TEST);
        int next=1-indexIV;
        glBindFramebuffer(GL_FRAMEBUFFER,surfaceFboIV[next]);
        glViewport(0,0,rwIV,rhIV);
        Program p=builtMS?gatherProgram:oneGather;
        passInfo(p,t,gust);
        geometryIV(p);
        bindMultisample(8,hdrColor);glUniform1i(p.u("uLit4"),8);
        feed(p,10,resultIV[indexIV],"uLastRay");feed(p,11,guideIV[indexIV],"uLastGuide");
        feed(p,12,depthTex,"uScreenZ");feed(p,13,nodesIII,"uTree");
        uniform(p.u("uBack4"),invViewProj);uniform(p.u("uPrev4"),prevMatrixIV);
        glUniform3f(p.u("uCamera4"),eye.x*1.22f,eye.y*1.22f,eye.z*1.22f);
        glUniform4i(p.u("uPass4"),workIV,phaseIV,cutIV?1:0,motionIV);
        glUniform3f(p.u("uOldButton"),oldLeftIV.x,oldLeftIV.y,oldLeftIV.z);
        glUniform2f(p.u("uGrid4"),rwIV,rhIV);
        glBindVertexArray(noMeshVao);glDrawArrays(GL_TRIANGLES,0,3);
        unbindMultisample(8);
        glUseProgram(smoothRay.id);
        feed(smoothRay,11,guideIV[next],"uGuide");
        for(int axis=0;axis<2;axis++){
            glBindFramebuffer(GL_FRAMEBUFFER,rayFboIV[axis]);
            feed(smoothRay,10,axis==0?resultIV[next]:rayTex[0],"uRays");
            glUniform2i(smoothRay.u("uAxis"),1-axis,axis);
            glDrawArrays(GL_TRIANGLES,0,3);
        }
        indexIV=next;
        stateIV=rayVisibility;
        oldLeftIV.set(leftIV);oldTipIV.set(shaftB);oldPenIV.set(penIV);
        openingIV=life.doorLetsIn(t,gust);
        oldCameraIV.set(eye);prevMatrixIV.set(viewProj);lightIV=garlandNow;prevWickIV=wickDown;
        mark("surface rays");
    }
    private void resolveIV(){
        feed(pTone,12,depthTex,"uScreenZ");
        feed(pTone,13,rayTex[1],"uSurfaceLit");
        feed(pTone,14,guideIV[indexIV],"uSurfaceGuide");
        glUniform2f(pTone.u("uGrid4"),rwIV,rhIV);
        glUniform1i(pTone.u("uPlan"),featuresIV);
        glUniform1f(pTone.u("uLens4"),proj.m11()*height);
    }
    // The two small targets are unused until bloom, which overwrites them completely.
    private void filterLensIV(){
        glUseProgram(filterIV.id);
        for(int i=0;i<2;i++){
            glBindFramebuffer(GL_FRAMEBUFFER,bloomFbo[i]);glViewport(0,0,bloomW[i],bloomH[i]);
            feed(filterIV,8,i==0?pictureTex:bloomTex[0],"uSource");
            glUniform1i(filterIV.u("uLinearize"),i==0?1:0);
            glDrawArrays(GL_TRIANGLES,0,3);
        }
    }
    private void lensUniforms(){
        glUniform1i(pDof.u("uWalk4"),movingIV&&optionIV(REFINE)?1:0);
        feed(pDof,11,bloomTex[0],"uHalf4");feed(pDof,12,bloomTex[1],"uQuarter4");
    }
    private void discsIV(float power){
        Program p=discIV;
        glUseProgram(p.id);
        uniform(p.u("uViewProj"),viewProj);
        glUniform3fv(p.u("uBulb"),bulbsNow);glUniform3fv(p.u("uBulbCol"),discTintV);
        glUniform1f(p.u("uShown"),cycle()?garlandNow*dayV.wireGain:garlandNow);
        glUniform2f(p.u("uTexel"),1f/width,1f/height);
        glUniform1f(p.u("uPower"),Math.min(1f,power));
        glUniform1f(p.u("uAperture"),(grip==null&&(watch==null||watch.state.phase<=0)?DOF_APERTURE:10f)*height/1080f);
        glUniform1f(p.u("uMaxBlur"),(grip==null&&(watch==null||watch.state.phase<=0)?DOF_MAX:10f)*height/1080f);
        glUniform1f(p.u("uTol"),focusTol);
        feed(p,9,depthTex,"uDepth");feed(p,10,focusTex[focusNow],"uFocus");
        glEnable(GL_BLEND);glBlendFunc(GL_ONE,GL_ONE);
        glDrawArrays(GL_TRIANGLES,0,bulbCount*6);
        glDisable(GL_BLEND);
    }
    private void resetIV(){
        for(int i=0;i<2;i++){
            if(rayFboIV[i]!=0)glDeleteFramebuffers(rayFboIV[i]);
            if(rayTex[i]!=0)glDeleteTextures(rayTex[i]);
            rayTex[i]=rayFboIV[i]=0;
            if(surfaceFboIV[i]!=0)glDeleteFramebuffers(surfaceFboIV[i]);
            if(guideIV[i]!=0)glDeleteTextures(guideIV[i]);
            if(resultIV[i]!=0)glDeleteTextures(resultIV[i]);
            surfaceFboIV[i]=guideIV[i]=resultIV[i]=0;
        }
        maskIV=0;seenIV=0;timeIV=-1f;ageIV=0;phaseIV=0;indexIV=0;
    }

    // V, the day/night cycle and the moving string lights (author, 15 Dec 2026).
    private static final int CYCLE=1<<24,FULL_V=CYCLE|FULL_IV;
    private boolean cycle(){return (lighting&CYCLE)!=0;}
    private String fifth(String file)throws IOException{
        return winterFiles.text("cycle",file)+"\n";
    }
    private final WinterWire cordV=new WinterWire();
    public BarDay dayV=new BarDay();
    private static final float REACH_V=21.5f;
    private static final int CYCLE_SLOT=2;
    private final FloatBuffer discTintV=BufferUtils.createFloatBuffer(72);
    private final FloatBuffer celestialV=BufferUtils.createFloatBuffer((8+90)*4);
    private final ArrayList<Program> twinsV=new ArrayList<>();
    private boolean fifthActive;
    private float wirePowerV;
    private int clockBufferV;
    private void pairV(Program original,String vert,String frag) throws IOException {
        String v=original.vert,f=original.frag;
        if(vert!=null){v="cycle-"+v;shaderText.put(v,skyHeaderV(vert));}
        if(frag!=null){f="cycle-"+f;shaderText.put(f,skyHeaderV(frag));}
        Program next=program(v,f);
        twinsV.add(original);twinsV.add(next);
        bindClock(next);
    }
    private String skyHeaderV(String s)throws IOException{
        int pos=s.indexOf('\n')+1;
        return s.substring(0,pos)+fifth("clock.glsl")+s.substring(pos);
    }
    // At 60-144 Hz the change per frame on the way back into darkness
    // can be less than a half-float step. Two 1x1 R32F targets are enough.
    private final int[] meterTexV=new int[2],meterFboV=new int[2];
    private void swapProgramsV(){
        for(int i=0;i<2;i++){
            int t=meterTexture[i];meterTexture[i]=meterTexV[i];meterTexV[i]=t;
            int f=meterFbo[i];meterFbo[i]=meterFboV[i];meterFboV[i]=f;
        }
        for(int i=0;i<twinsV.size();i+=2){
            Program a=twinsV.get(i),b=twinsV.get(i+1);
            int id=a.id;a.id=b.id;b.id=id;
            var cache=a.uniforms;a.uniforms=b.uniforms;b.uniforms=cache;
        }
    }
    private static void swapFacesV(Part p){
        if(p.limitV==null)return;
        int[] cache=p.limit;p.limit=p.limitV;p.limitV=cache;
        int index=p.pointsIndex;p.pointsIndex=p.indexV;p.indexV=index;
        FaceDataT data=p.faceDataT;p.faceDataT=p.faceDataVT;p.faceDataVT=data;
    }
    // 21 Dec, author. The pendants now come from the room models in every light mode.
    private void buildWireV(){
        moving.add(cordV.mesh);
    }
    // Only the standalone verifier reads these. No readback on the live path.
    public float exposureForCheck(){
        int bound=glGetInteger(GL_READ_FRAMEBUFFER_BINDING);
        KnoxPixels pack=KnoxPixels.pack();
        try{
            glBindFramebuffer(GL_READ_FRAMEBUFFER,meterFbo[meterIndex]);
            float[] ev=new float[1];
            glReadPixels(0,0,1,1,GL_RED,GL_FLOAT,ev);
            return ev[0];
        }finally{
            pack.close();
            glBindFramebuffer(GL_READ_FRAMEBUFFER,bound);
        }
    }
    public void wireForCheck(float[] samples){
        for(int i=1;i<LAMPS;i++){
            int b=4*(i-1);
            System.arraycopy(positions,i*4,samples,b,3);
            samples[b+3]=radiance[i*3]+radiance[i*3+1]+radiance[i*3+2];
        }
    }
    public void cutForCheck(){oldHourV=-1.;wasWalking=false;}
    private void cycleInit(){
        clockBufferV=glGenBuffers();allBuffers.add(clockBufferV);
        glBindBuffer(GL_UNIFORM_BUFFER,clockBufferV);
        glBufferData(GL_UNIFORM_BUFFER,4L*celestialV.capacity(),GL_DYNAMIC_DRAW);
        glBindBuffer(GL_UNIFORM_BUFFER,0);
        try{
            installFifth();
            installVI();

        }catch(IOException e){throw new IllegalStateException("Winter V",e);}
    }
    private void cycleRelease(){
        releaseVI();
        if(fifthActive)swapProgramsV();
        for(int i=1;i<twinsV.size();i+=2)glDeleteProgram(twinsV.get(i).id);
        twinsV.clear();
        for(int i=0;i<2;i++){
            if(meterFboV[i]!=0)glDeleteFramebuffers(meterFboV[i]);
            if(meterTexV[i]!=0)glDeleteTextures(meterTexV[i]);
        }
        if(brightOne5!=null)glDeleteProgram(brightOne5.id);
        if(brightMS5!=null)glDeleteProgram(brightMS5.id);
        brightOne5=brightMS5=null;
        if(clockBufferV!=0)glBindBufferBase(GL_UNIFORM_BUFFER,CYCLE_SLOT,0);
    }
    private void cycleBegin(float time,float dt,float gust){
        modeVI();
        if(cycle()!=fifthActive){
            fifthActive=cycle();
            swapProgramsV();
            for(int i=0;i<still.size();i++)swapFacesV(still.get(i));
            for(int i=0;i<moving.size();i++){
                Part part=moving.get(i);
                if(part.moves==SWAG||part.moves==GARLAND)
                    part.hidden=part==cordV.mesh?!fifthActive:fifthActive;
            }
            if(!fifthActive)restoreSunV();
            previousMode=-1;wasWalking=false;focusFresh=true;
        }
        if(!fifthActive)return;
        if(winter()&&!sixthActive)swapProgramsVI();
        int snowBeforeVI=dayV.snow();
        if(winter())dayV.snow(windVI.snowNow());
        dayV.evaluate(gust);
        if(winter())dayV.snow(snowBeforeVI);
        setSunV();
    }
    private void lightStringV(float time){
        // A single dye adds up in the same channel across the entire strand.
        boolean solid = GarlandPalette.colour != null;
        wirePowerV=dayV.wireGain*garlandNow*(solid ? .4f : 1f);
        lightsActive=wirePowerV>.0002f?LAMPS:1;
        for(int k=0;k<3;k++)radiance[k]*=dayV.oilGain;
        int program = GarlandPalette.program;
        bulbsNow.clear();discTintV.clear();
        for(int i=1;i<LAMPS;i++){
            int b=(i-1)*3;
            sway(cordV.centers[b],cordV.centers[b+1],cordV.centers[b+2],swayed,0);
            float contact=1.f+.012f*(float)Math.sin(time*(4.15f+.07f*i)+3.71f*i)
                            +.003f*(float)Math.sin(12.3f*time+i*1.63f);
            if(program==0 && (i==11||i==21)){
                float loose=(float)Math.max(0,Math.sin(.849f*time+1.79f*i));
                loose*=loose;loose*=loose;loose*=loose;loose*=loose;
                contact-=loose*(.09f+.082f*(float)Math.sin(19f*time));
            }
            float rise=1.f-garlandNow;
            float power=wirePowerV*contact*(1.f-.14f*rise*(1.f+(float)Math.sin(i*2.39f)));
            for(int j=0;j<3;j++){
                bulbsNow.put(swayed[j]);
                positions[i*4+j]=swayed[j]/U;
                float col=GarlandPalette.colour==null ? cordV.tints[b+j] : GarlandPalette.colour[j];
                radiance[i*3+j]=power*(.52f*col+.032f);
                discTintV.put(col*contact*(solid ? .8f : 1f));
            }
            positions[i*4+3]=REACH_V;
        }
        // The baked indirect pass has one channel for the entire string.
        if(solid) wirePowerV *= .5f;
        bulbsNow.flip();discTintV.flip();
    }
    private void uploadWeatherV(float t){
        BarDay d=dayV;
        celestialV.clear();
        celestialV.put(d.sun).put(d.day).put(d.moon).put(d.lunar)
                .put(d.sky).put(d.dusk).put(d.beam).put(d.clear)
                .put(d.zenith).put(d.haze).put(d.horizon).put(d.weather)
                .put(d.axis).put(t).put(wirePowerV).put(radiance[0]/.474f).put((float)d.hour()).put(GarlandPalette.program);
        // Keep the entire glass assembly in the same frame as the moving cable.
        for(int i=0;i<cordV.mounts.length;i+=3){
            float[] a=cordV.mounts;
            sway(a[i],a[i+1],a[i+2],swayed,0);
            if(i%9==0&&tune(REFRACTION)){
                int at=i/3;bulbsT[at]=swayed[0];bulbsT[at+1]=swayed[1];bulbsT[at+2]=swayed[2];
            }
            // The fourth component of each mount is free. First three carry RGB.
            celestialV.put(swayed[0]/U).put(swayed[1]/U).put(swayed[2]/U)
                .put(i<9 && GarlandPalette.colour!=null ? GarlandPalette.colour[i/3] : 0f);
        }
        celestialV.flip();
        glBindBufferBase(GL_UNIFORM_BUFFER,CYCLE_SLOT,clockBufferV);
        glBufferSubData(GL_UNIFORM_BUFFER,0,celestialV);
        glBindBuffer(GL_UNIFORM_BUFFER,0);
    }
    private void sunDirectionV(Program p){
        if(cycle())glUniform3f(p.u("uLightDir"),-dayV.axis[0],-dayV.axis[1],-dayV.axis[2]);
        else glUniform3f(p.u("uLightDir"),DIR.x,DIR.y,DIR.z);
    }
    private final Matrix4f oldSunV=new Matrix4f();
    private float oldExtentV,oldUScaleV,oldVScaleV;
    private final Vector3f priorSunV=new Vector3f(),axisU=new Vector3f(),axisV=new Vector3f();
    private void rememberSunV(){
        priorSunV.zero();oldSunV.set(lightMatrix);
        oldExtentV=shadowDepthRange;oldUScaleV=shadowUvX;oldVScaleV=shadowUvY;
    }
    private void restoreSunV(){
        lightMatrix.set(oldSunV);shadowDepthRange=oldExtentV;
        shadowUvX=oldUScaleV;shadowUvY=oldVScaleV;
        priorSunV.zero();shadowBuilt=false;
    }
    // Orthographic moving sun/moon. Fit the full quadrilateral of openings, plus
    // blockers on both sides. Retain the IV texture size and do not allocate on drag.
    private void setSunV(){
        float[] d=dayV.axis;
        if(priorSunV.distanceSquared(-d[0],-d[1],-d[2])<1.e-10f)return;
        Vector3f f=priorSunV.set(-d[0],-d[1],-d[2]);
        Vector3f u=axisU.set(f.z,0,-f.x).normalize();
        Vector3f v=f.cross(u,axisV).normalize();
        float x=1.09f*U,y=1.33f*U,z=WALL_Z;
        float w=U*(7.58f*Math.abs(u.x)+.84f);
        float h=U*(7.58f*Math.abs(v.x)+2.86f*Math.abs(v.y)+.68f);
        float start=f.dot(x,y,z)-(4.4f*Math.abs(f.x)+1.55f*Math.abs(f.y)+2.4f)*U;
        shadowDepthRange=22.75f*U;
        shadowUvX=1f/w;shadowUvY=1f/h;
        float a=2f/w,b=2f/h,c=2f/shadowDepthRange;
        lightMatrix.set(
           u.x*a,v.x*b,f.x*c,0,u.y*a,v.y*b,f.y*c,0,u.z*a,v.z*b,f.z*c,0,
           -u.dot(x,y,z)*a,-v.dot(x,y,z)*b,-start*c-1,1);
        shadowBuilt=false;
    }
    // Author 15 Dec: keep the older index buffers intact, including their draw
    // order. Only the V camera and its depth prepass defer these static faces.
    private void splitServiceV(Part p){
        if(p.moves!=STILL||p.glass||p.texture==null||(p.tumblers==null&&!p.texture.contains("bar_atlas")&&!p.texture.contains("bar_fittings"))||p.finish==null)return;
        int count=0;
        for(int i=0;i<p.indexCount;i+=3){
            int k=p.indices[i];
            if((p.finish[k]==5&&(p.data[k*STRIDE+2]>2*U||(p.tumblers!=null&&p.tumblers.get(k)))))count+=3;
        }
        if(count==0)return;
        IntBuffer faces=staging.indices(p.indexCount);
        int solid=0,clear=p.indexCount-count;
        for(int i=0;i<p.indexCount;i+=3){
            int k=p.indices[i];
            boolean glass=(p.finish[k]==5&&(p.data[k*STRIDE+2]>2*U||(p.tumblers!=null&&p.tumblers.get(k))));
            if(glass)indexGlassT(p,i);
            faces.put(glass?clear:solid,p.indices,i,3);
            if(glass)clear+=3;else solid+=3;
        }
        p.serviceCount=count;
        p.serviceIndex=glGenBuffers();allBuffers.add(p.serviceIndex);
        glBindBuffer(GL_ELEMENT_ARRAY_BUFFER,p.serviceIndex);
        glBufferData(GL_ELEMENT_ARRAY_BUFFER,faces,GL_STATIC_DRAW);
        glBindBuffer(GL_ELEMENT_ARRAY_BUFFER,p.ibo);
        if(AUDIT)System.out.println("Bar glass triangles "+count/3);
    }
    private void serviceV(Program p){
        uniform(p.u("uModel"),identity);
        uniform3(p.u("uNormalMat"),identity3);
        glUniform1i(p.u("uService5"),1);
        for(int i=0;i<still.size();i++){
            Part part=still.get(i);
            if(part.serviceCount==0)continue;
            glBindVertexArray(part.vao);
            glBindBuffer(GL_ELEMENT_ARRAY_BUFFER,part.serviceIndex);
            glDrawElements(GL_TRIANGLES,part.serviceCount,GL_UNSIGNED_INT,4L*(part.indexCount-part.serviceCount));
            glBindBuffer(GL_ELEMENT_ARRAY_BUFFER,part.ibo);
        }
        glUniform1i(p.u("uService5"),0);
        uniform(p.u("uModel"),cordV.mesh.now);
        uniform3(p.u("uNormalMat"),cordV.mesh.normalNow);
    }
    private void refractorV(Program p){
        // The cord is last among opaque meshes. Reuse the linear scene target
        // until the tonemap takes ownership of it. No new full-screen texture.
        glBindFramebuffer(GL_DRAW_FRAMEBUFFER,pictureFbo);
        boolean shelf=true;
        if(tune(REFRACTION))shelf=glassT();
        else glBlitFramebuffer(0,0,width,height,0,0,width,height,GL_COLOR_BUFFER_BIT,GL_NEAREST);
        glBindFramebuffer(GL_DRAW_FRAMEBUFFER,hdrFbo);
        bindTexture(12,pictureTex);
        uniform(p.u("uLensVP5"),viewProj);
        if(profile)mark("copy");
        if(shelf)serviceV(p);
    }
private static String spanV(String text,String start,String stop,String newCode){
        int a=text.indexOf(start),b=text.indexOf(stop,a+start.length());
        if(a<0||b<0)throw new IllegalStateException("Missing V shader range "+start+" ... "+stop);
        return text.substring(0,a)+newCode+text.substring(b);
    }
    private static String changeV(String text,String before,String after){
        if(!text.contains(before))throw new IllegalStateException("Missing V shader fragment "+before);
        return text.replace(before,after);
    }
    private String distanceV(String text)throws IOException{
        int pos=text.indexOf("float inverseFalloff(");
        if(pos<0)throw new IllegalStateException("No falloff");
        return text.substring(0,pos)+fifth("lightV.glsl")+text.substring(text.indexOf("\n}",pos)+2);
    }
    private String bounceV(Program p)throws IOException{
        String fs=distanceV(shaderText.get(p.frag));
        int pos=fs.indexOf("vec3 fromWire(");
        if(pos<0)throw new IllegalStateException("No lamps");
        fs=fs.substring(0,pos)+fifth("stringV.glsl")+fs.substring(fs.indexOf("\n}",pos)+2);
        fs=fs.replace("if(q.z< -3.72)light+=fromWire(q,n)*1.23;","light+=fromWire(q,n)*1.92;")
             .replace("if(q.z< -3.76)incident+=fromWire(q,n);","incident+=fromWire(q,n);");
        fs=sunlightV(fs);
        return fs;
    }
    private String roomV()throws IOException{
        String fs=distanceV(shaderText.get(roomIV.frag));
        fs=spanV(fs,"float bulbVisibility(","vec4 coeff(",fifth("shadows.glsl"));
        fs=spanV(fs,"int start=metres.z< -1.65?1:0;","vec3 edgeColour=",
             "int start=1,stop=uCount;\n        ");
        fs=patchIV(fs,"vec4 tex = texture(uTexture, vUv);","vec4 tex=vFinish>=40?vec4(1.):texture(uTexture,vUv);");
        fs=patchIV(fs,"void main()",fifth("refract.glsl")+fifth("bulb.glsl")+"\nvoid main()");
        fs=patchIV(fs,"if (uYard)","if(vFinish>=40){fragColor=vec4(hanging5(metres,normal,view),vFinish==43?15./128.:.0);return;}\n if (uYard)");
        fs=spanV(fs,"if(!enabled(AREA)||d2>1.3)return bulbVisibility(pt,i,nl);","if(!uArea3||!enabled(AREA)",
             "return bulbVisibility(pt,i,nl);\n    }\n    ");
        fs=patchIV(fs,"light+=min(vec3(.226),field.rgb*vec3(4.09,3.59,3.46));",
               "light+=min(vec3(.53),field.rgb*vec3(4.26,4.01,3.91));");
        fs=patchIV(fs,"shine+=edgeColour*incident;",
            "if(i>0){\n"+
            " float a=clamp(dot(reflect(-view,n),l),0.,1.);\n"+
            " float width=clamp(finish.rough*finish.rough,.025,.75);\n"+
            " float spark=exp2((a-1.)*mix(1220.,42.,width));\n"+
            " float gloss=finish.coat*(.24+.42*finish.metal+.47*finish.glass);\n"+
            " shine+=uTint[i]*(gloss*mask*spark*nl/(1.+d2*.104));\n"+
            "}\n shine+=edgeColour*incident;");
        fs=patchIV(fs,"vec3 button(vec3 p,vec3 v,vec3 n,vec3 paint){",fifth("catchlight.glsl")+
               "vec3 button(vec3 p,vec3 v,vec3 n,vec3 paint){");
        fs=patchIV(fs,"vec3 sparkle=pointsInGlass(p,r,280.);","vec3 sparkle=pointsInGlass(p,r,770.)+catches5(p,v,n,edge);");
        fs=patchIV(fs,"vec3 dome=vec3(.014,.022,.03)*",
               "vec3 dome=(sky5.rgb*.032+filament5*vec3(.008,.003,.001))*");
        fs=patchIV(fs,"(.81+.24*edge)+edge*vec3(.028,.039,.046);",
                "(.81+.24*edge)+edge*(sky5.rgb*.051+vec3(.023,.011,.004)*flame5+vec3(.014,.012,.008)*filament5);");
        fs=patchIV(fs,"rimLight*scoring;","rimLight*scoring*min(1.,dim5()+.37*flame5+.44*filament5);");
        fs=patchIV(fs,"accents+=uTint[i]*(pin*(i==0?1.32:.74)+.056*pow(a,110.))/(1.+len2*.019);",
          "float through=i==0?1.:bulbVisibility(p,i,.56);\n"+
          "        accents+=uTint[i]*through*(pin*(i==0?1.32:1.04)+.043*pow(a,110.))/(1.+len2*.011);");
        fs=patchIV(fs,"vec3 result=(albedo*light+shine)*occ+albedo*uEmit;",
            "vec3 result=(albedo*light+shine)*occ+albedo*uEmit+sign5(metres,view,albedo);");
        fs=patchIV(fs,"float windowShade(",studyText("soft_shadows.glsl")+"float windowShade(");
        fs=patchIV(fs,"mat2 spin=turn(pixelNoise(gl_FragCoord.xy)*1.6);","mat2 spin=turn(.813);");
        fs=patchIV(fs,"float z=textureLod(uSills,vec2((xy.x+slot)*.5,xy.y),0.).r;\n        float distance=uv.z-bias+dot(d,slope)-z;\n        if(distance>0.){blockers++;gap+=distance;}","barBlockers(uSills,xy,slot,uv.z-bias+dot(d,slope),bias,gap,blockers);");
        fs=patchIV(fs,"float z=textureLod(uSills,vec2((xy.x+slot)*.5,xy.y),0.).r;\n        lit+=smoothstep(-.4,.4,(z-uv.z-dot(d,slope))/bias+1.);","lit+=barVisibility(uSills,xy,slot,uv.z+dot(d,slope)-bias,bias);");
        fs=patchIV(fs,"float delta=compare-textureLod(uShadow,q.xy+offset,0.).x;\n        if(delta>0.){weight+=1.;sum+=delta;}","barBlockers(uShadow,q.xy+offset,-1.,compare,bias,sum,weight);");
        fs=patchIV(fs,"if(weight<.1&&textureLod(uShadow,q.xy,0.).r>=q.z-bias)return 1.;","if(weight<.001&&barVisibility(uShadow,q.xy,-1.,q.z-bias,bias)>.999)return 1.;");
        fs=patchIV(fs,"float z=textureLod(uShadow,q.xy+o,0.).x;\n        lit+=smoothstep(-.4,.4,(z-q.z-dot(slope,o))/bias+.94);","lit+=barVisibility(uShadow,q.xy+o,-1.,q.z+dot(slope,o)-.94*bias,bias);");
        fs=roomDayV(fs);
        fs=patchIV(fs,"void main()",fifth("fixtures.glsl")
            .replace("bool amber=id==7||id==36||id==8;", "bool cup=p.z<1.35;bool amber=!cup&&(id==7||id==36||id==8);")
            .replace("bool green=id==6||id==35;", "bool green=!cup&&(id==6||id==35);")
            .replace("float wall=amber||green?.0046:.0026;", "float heel=1.-smoothstep(1.115,1.131,p.y);float wall=cup?.006+.008*heel:amber||green?.0046:.0026;")
            .replace("vec2 bent=clamp(uv+clamp(delta,-pixel*8.,pixel*8.),pixel,1.-pixel);",
                "vec2 reach=pixel*(cup?38.:8.);if(cup){delta=delta*2.7/(1.+abs(delta)/(pixel*32.));} vec2 bent=clamp(uv+clamp(delta,-reach,reach),pixel,1.-pixel);")
            .replace("vec3 serviceGlass5(", studyText("tumbler_view.glsl")+ "vec3 serviceGlass5(")
            .replace("vec3 through=textureLod(uTexture,bent,0.).rgb*", "vec3 through=(cup?tumblerView(bent,pixel,projected.w,max(heel,edge)):textureLod(uTexture,bent,0.).rgb)*")
            .replace("return through*(1.-rim)+reflection;", studyText("tumbler_finish.glsl"))+"\nvoid main()");
        fs=patchIV(fs,"vec4 tex=vFinish>=40?vec4(1.):texture(uTexture,vUv);",
            "if(uService5){fragColor=vec4(serviceGlass5(vWorld*1.22,unit(vNormal),unit(uEye-vWorld)),5./128.);return;}\n"+
            "vec4 tex=vFinish>=20?vec4(1.):texture(uTexture,vUv);");
        fs=patchIV(fs,"vec4 wear4=finishIV(finish,albedo,metres,normal,view,footprint);",
            "vec4 wear4=finishIV(finish,albedo,metres,normal,view,footprint);\n"+
            "    fittings5(finish,albedo,metres,normal,footprint,wear4);");
        return fs;
    }
    private String airV()throws IOException{
        String fs=shaderText.get(airIV.frag);
        fs=spanV(fs,"if(uCount>1&&metres.y>1.5","// Real silhouettes",
           "if(uCount>1 && metres.z< -3.8){\n"+
           "   int nearX=int(clamp((metres.x+5.8)*2.4,0.,20.));\n"+
           "   vec3 tint=vec3(0.);\n"+
           "   for(int i=max(1,nearX-2);i<=min(24,nearX+(nearX>14?9:4));i++)\n"+
           "       tint+=warmMist(metres,i,dir,8.85);\n"+
           "   float patchy=.69+.47*noise(drift(metres,uGust)*2.8);\n"+
           "   other+=tint*(.027+.024*smoke)*trans*patchy;\n"+
           "}\n        ");
        fs=patchIV(fs,"void main()",studyText("shaft_coverage.glsl")+"void main()");
        fs=patchIV(fs,"float t=start+(.12+.76*pixelNoise(gl_FragCoord.xy))*stride;","float phase=pixelNoise(gl_FragCoord.xy); float jitter=(phase-.5)*.4; float t=start+(.5+jitter)*stride;");
        fs=patchIV(fs,"if(min(ls.x,ls.y)<0.||max(ls.x,ls.y)>1.||ls.z>=1.||textureLod(uShadow,ls.xy,0.).x<ls.z-.00014)continue;","float coverage=shaftCoverage(ls-stepLs*jitter,stepLs,phase); if(coverage<=0.)continue;");
        fs=patchIV(fs,"sun+=power*distanceFade","sun+=coverage*power*distanceFade");
        fs=patchIV(fs,"trans*=exp(-(.013+.021*sheet*incoming)*stride);","trans*=exp(-(.013+.021*sheet*incoming)*stride*coverage);");
        fs=patchIV(fs,"fragColor=vec4(air,1.);","fragColor=vec4(air,20./(200.-199.9*depth));");
        fs=climateV(fs).replace("vec3(.191,.298,.411)*smoke","sky5.rgb*.41*smoke")
            .replace("sun*scatter*uAirColor*vec3(.88,1.02,1.11)","sun*scatter*beam5.rgb*vec3(.79,.834,.871)");
        return fs;
    }
    private void installFifth() throws IOException{
        pairV(roomIV,null,roomV());
        pairV(airIV,null,airV());
        for(Program p:new Program[]{sourceIV,probeIV,gatherProgram,oneGather,relayIV})pairV(p,null,bounceV(p));
        skiesV();
        eyeV();
    }
// Each pass receives the same light in scene space. The film only maps
    // luminance; it never simulates night by painting daytime pixels blue.
    private String climateV(String fs){
        return fs.replace("vec2(.17,-.42)*(point.z+8.)","(axis5.xy/axis5.z)*(point.z+8.)")
            .replace("return mix(1.23,.59-.27*uWeather.y,veil);",
                     "return mix(1.,mix(1.08,.61-.31*uWeather.y,veil),storm5);")
            .replace("cloud*(.57+.43*uWeather.y)","storm5*cloud*(.57+.43*uWeather.y)")
            .replace("return clamp((.33+.67*front)*(1.-.84*uWeather.y),.04,1.);",
                     "return mix(1.,clamp((.33+.67*front)*(1.-.84*uWeather.y),.039,1.),storm5);")
            .replace("return vec3(.026,.062,.105)*incident", "return sky5.rgb*vec3(.049,.086,.117)*incident")
            .replace("float farMix=clamp(.17+.71*mist-.137*clear,.0,1.)*fade;",
                     "float farMix=(.031+storm5*clamp(.16+.87*mist-.137*clear,.0,1.))*fade;")
            .replace("vec3 white=vec3(.439,.551,.644)*", "vec3 white=mix(sky5.rgb,horizon5.rgb,.41)*.763*")
            .replace("vec3 wall=white-mix(vec3(.32,.365,.391),vec3(.37,.431,.461),eddy)*reveal*house.y;",
                     "vec3 wall=white*max(.11,1.-(.78+.14*eddy)*reveal*house.y)+beam5.rgb*(.015+.044*house.y);");
    }
    private String sunlightV(String fs){
        return climateV(fs)
            .replace("normalize(vec3(-.17,.42,-1.))","axis5.xyz")
            .replace("vec3 sky=vec3(.535,.72,.92)*shaftPower(p);",
                     "vec3 sky=sky5.rgb*shaftPower(p);")
            .replace("return sky*(1.+.26*uWeather.y);","return sky;")
            .replace("skyAt(q)*(.064+.035*n.y+clearSky(q)*b.w*2.7)",
                "skyAt(q)*(.061+.036*n.y)+beam5.rgb*shaftPower(q)*clearSky(q)*max(.0,dot(axis5.xyz,n))*2.35")
            .replace("skyAt(q)*(.078+.039*n.y+2.25*nd*clearSky(q))",
                "skyAt(q)*(.078+.039*n.y)+beam5.rgb*shaftPower(q)*2.25*nd*clearSky(q)")
            .replace("skyAt(pos)*(.112+.046*n.y+2.03*nd*clearSky(pos))",
                "skyAt(pos)*(.112+.046*n.y)+beam5.rgb*shaftPower(pos)*2.03*nd*clearSky(pos)")
            .replace("replacement*(vec3(.093,.113,.139)+", "replacement*(diffuse5()*vec3(.093,.113,.139)+")
            .replace("lamps+vec3(.027,.020,.013)", "lamps+diffuse5()*vec3(.027,.020,.013)")
            .replace("colour=old.rgb;","colour=old.rgb*diffuse5();")
            .replace("colour=vec3(.015,.019,.023);","colour=sky5.rgb*.025;")
            .replace("vec3(.021,.016,.009)","diffuse5()*vec3(.021,.016,.009)")
            .replace("return vec3(.025,.037,.053);","return sky5.rgb*.052;");
    }
    private String roomDayV(String fs)throws IOException{
        fs=spanV(climateV(fs),"vec3 street(","// Same outside clock",fifth("street.glsl").replace("c*=.93+.055*ice+.022*scud;", "c*=mix(vec3(.74,.838,.948),vec3(1.,.992,.978),smoothstep(-.86,.91,ice+.24*scud+.21*sin(p.x*3.1-p.z)));"));
        fs=patchIV(fs,"field.rgb+=coeff(vol,uv,4.).rgb*uFire+coeff(vol,uv,5.).rgb*uFestoon;",
            // Keep sky accessibility from the prepass. Emitter colours and contacts
            // use the moving lamps in the two live relays instead of the old wire.
            "field.rgb=field.rgb*diffuse5()+coeff(vol,uv,4.).rgb*uFire;");
        fs=patchIV(fs,"light=base*mix(.22,1.,access)","light=base*diffuse5()*mix(.22,1.,access)");
        fs=patchIV(fs,"vec3 sun=uSky*power*visible*wind;","vec3 sun=beam5.rgb*power*visible*wind;");
        fs=patchIV(fs,"sun*=mix(vec3(1.),vec3(.85,.996,1.12),.36*uWeather.z+.64*snowHaze);",
                     "sun*=mix(vec3(1.),vec3(.88,.97,1.04),storm5*(.32+.51*snowHaze));");
        fs=patchIV(fs,"float penumbra=clamp(sum/max(1.,weight)*uShadowScale.z*.031,.0014,.095);",
             "float penumbra=clamp(sum/max(1.,weight)*uShadowScale.z*mix(.056,.013,clear5),.0014,.132);");
        fs=patchIV(fs,"vec3 prior=room.rgb*weather+emit.rgb*uFestoon+",
             "vec3 prior=room.rgb*diffuse5()*weather+emit.rgb*uFestoon*.42+");
        fs=patchIV(fs,"vec3 result=(window+spec)*f.coat*f.tint*open;",
             "vec3 result=(window+spec)*f.coat*f.tint*open*diffuse5();");
        fs=fs.replace("vec3(.48,.65,.82)*pow","sky5.rgb*.91*pow")
             .replace("vec3(.61,.76,1.)*exp","sky5.rgb*1.08*exp")
             .replace("vec3(.43,.64,.87)*environmentWindow","sky5.rgb*.93*environmentWindow")
             .replace("vec3(.34,.58,.81)*small","sky5.rgb*.85*small")
             .replace("vec3(.075,.102,.136)*access*fibre","sky5.rgb*.144*access*fibre")
             .replace("vec3(.008,.025,.049)*max","diffuse5()*vec3(.008,.025,.049)*max")
             .replace("vec3(.032,.067,.105)*spec4","diffuse5()*vec3(.032,.067,.105)*spec4")
             .replace("vec3(.046,.089,.129)*pow","diffuse5()*vec3(.046,.089,.129)*pow")
             .replace("vec3(.037,.073,.106)*(.54+grazes)","diffuse5()*vec3(.037,.073,.106)*(.54+grazes)")
             .replace("float incoming=shaftPower(p)*","float incoming=dim5()*shaftPower(p)*")
             .replace("float feed=1.-.73*uWickDown;","float feed=(1.-.73*uWickDown)*clamp(.31+.69*sqrt(flame5),.31,1.31);");
        String reflect="(diffuse5()*.48+vec3(.081,.071,.058)*filament5+vec3(.66,.38,.16)*flame5)";
        fs=fs.replace("vec3(.081,.046,.017),paper",reflect+"*vec3(.081,.046,.017),paper")
             .replace("vec3(.078,.050,.014)*(.76+.31*side)",reflect+"*vec3(.078,.050,.014)*(.76+.31*side)")
             .replace("vec3(.009,.013,.017)*bloom+",reflect+"*(vec3(.009,.013,.017)*bloom+")
             .replace("bead+ring*(.037+.18*rim);","bead+ring*(.037+.18*rim));")
             .replace("vec3(.23,.36,.53)*rim","diffuse5()*vec3(.23,.36,.53)*rim")
             .replace("vec3(.047,.031,.011)*surface",reflect+"*vec3(.047,.031,.011)*surface")
             .replace("vec3(.23,.41,.76)*environmentWindow", "sky5.rgb*.69*environmentWindow")
             .replace("vec3(.034,.012,.002)*transmittance","diffuse5()*vec3(.034,.012,.002)*transmittance")
             .replace("vec3(.30,.43,.54)*environmentWindow","sky5.rgb*.59*environmentWindow")
             .replace("(.045+.12*heat)*glint+flare+","(.045+.12*heat)*glint+flare*"+reflect+"+")
             .replace("(.56+.44*uFire);","(.56*diffuse5()+.44*uFire);")
             .replace("vec3(.086,.048,.021)*(sliver",reflect+"*vec3(.086,.048,.021)*(sliver");
        return fs;
    }
    private void skiesV()throws IOException{
        String fs=climateV(shaderText.get(skyIV.frag));
        pairV(skyIV,null,fs.substring(0,fs.indexOf("void main()"))+fifth("sky.glsl"));
        pairV(pWalker,null,changeV(shaderText.get(pWalker.frag),"uColor * shade","uColor * shade * diffuse5()"));
        pairV(pSnow,null,changeV(shaderText.get(pSnow.frag),"mix(uColor, uPale, vPale)",
            "mix(uColor,uPale,vPale)*(diffuse5()+beam5.rgb*.18)"));
        String frost=shaderText.get(glassIV.frag)
            .replace("vec3(.336,.504,.656)*","sky5.rgb*.71*")
            .replace("vec3(.31,.44,.55)*","sky5.rgb*.58*")
            .replace("tex.rgb*vTint.rgb+glint","tex.rgb*vTint.rgb*diffuse5()+glint");
        pairV(glassIV,null,frost);
        String nap=shaderText.get(strandIV.vert)
            .replace("vec3(.131,.202,.297)*cold","diffuse5()*vec3(.131,.202,.297)*cold")
            .replace("vec3(.038,.087,.164)*scattering","diffuse5()*vec3(.038,.087,.164)*scattering");
        pairV(strandIV,nap,null);
        String dust=climateV(shaderText.get(motesIV.vert));
        dust=patchIV(dust,"vLit=vec3(transmission*shaftPower(p*1.22)*1.24);",
            "vLit=beam5.rgb*transmission*shaftPower(p*1.22)*1.46+sky5.rgb*.073;");
        dust=patchIV(dust,"if(uCount>1&&p.z< -5.2)for(int i=1;i<uCount;i++)vLit+=gleam(p*1.22,i,1.32)*.46;",
            "if(uCount>1)for(int i=1;i<uCount;i++)vLit+=gleam(p*1.22,i,4.81)*.61;");
        pairV(motesIV,dust,null);
        String smoke=climateV(shaderText.get(puffIV.vert));
        smoke=patchIV(smoke,"vColor = max(colour, uDark[kind]*.72);",
             "vColor=max(colour,uDark[kind]*.72)*(.54*diffuse5()+.46*beam5.rgb)+vec3(.034,.012,.004)*flame5+vec3(.024,.012,.011)*filament5;");
        pairV(puffIV,smoke,null);
        String prism=climateV(shaderText.get(prismIV.vert))
            .replace("vec3(.0111,.0062,.0027)*shaftPower(entry)","vec3(.0111,.0062,.0027)*diffuse5()*shaftPower(entry)");
        pairV(prismIV,prism,null);
        String mirror=climateV(shaderText.get(reflectedII.frag))
            .replace("vec3(.195,.238,.29)*","sky5.rgb*.351*")
            .replace("vec3(.015,.021,.025)*pow","diffuse5()*vec3(.015,.021,.025)*pow");
        pairV(reflectedII,null,mirror);
    }
// Fifth study optics. Bloom runs in output pixels, on visible light only.
    private Program brightMS5,brightOne5;
    private void eyeV()throws IOException{
        String fs=shaderText.get(glareIV.frag);
        fs=patchIV(fs,"void main()",fifth("glow.glsl")+"\nvoid main()");
        fs=patchIV(fs,"col*=strength;","col=col*strength+exposed5();");
        brightMS5=installIV("glow5","quad.vert",fs);
        brightOne5=installIV("glow5single","quad.vert",patchIV(fs,"#version 330 core","#version 330 core\n#define SINGLE5 1"));
        for(Program p:new Program[]{toneIV,oneToneIV}){
            String fog=shaderText.get(p.frag)
                .replace("vec3(0.75, 0.80, 0.82), 1.0", "diffuse5()*vec3(0.75, 0.80, 0.82), 1.0")
                .replace("vec3(0.051, 0.090, 0.110)", "diffuse5()*vec3(.051,.090,.110)+vec3(.008,.003,.001)*flame5+vec3(.019,.011,.008)*filament5");
            fog=patchIV(fog,"void main()",studyText("air_resolve.glsl")+ "void main()");
            fog=patchIV(fog,"float ao = texture(uAo, vUv).r;","vec3 shafts=vec3(0.); float ao = texture(uAo, vUv).r;");
            fog=patchIV(fog,"float d = texelFetch(uDepth, at, i).r;","float d = texelFetch(uDepth, at, i).r; shafts+=airAtDepth(d);");
            fog=patchIV(fog,"vec3 air = texture(uAir, vUv).rgb;","vec3 air=shafts/float(uSamples);");
            pairV(p,null,fog);
        }
        String eye=shaderText.get(meterII.frag)
            .replace(".036,.76);",".009,.91);")
            .replace("clamp(1.042+.261*tanh(1.66*log(.181/avg))-.06*white/weight,.77,1.29)",
                "clamp(1.021+.147*tanh(1.43*log(.093/avg))-.089*white/weight+.047*(1.-day5),.786,1.23)")
            .replace("uStepEye.y<.5?1.:", "uStepEye.y<.5?target:")
            .replace("gap<0.?1.92:1.04","gap<0.?2.42:.94")
            .replace("smoothstep(.003,.031,abs(gap))","smoothstep(.00037,.0061,abs(gap))");
        pairV(meterII,null,eye);
        String film=shaderText.get(finalIV.frag);
        film=patchIV(film,"vec3 c=direct+(.67*halo+.39*skirt)*uBloomPower;",
            "float luma5=dot(direct,vec3(.2126,.7152,.0722));\n"+
            "    vec3 glare=(.82*halo+.26*skirt)*uBloomPower;\n"+
            "    glare=glare/(1.+glare*1.89);\n"+
            "    vec3 c=direct+glare*(1.-smoothstep(.32,.89,luma5)*.84)*mix(1.24,.81,day5);");
        film=patchIV(film,".16+.224*uOnFoot",".14+.19*uOnFoot");
        pairV(finalIV,null,film);
    }
    private void bindBrightV(){
        bindMultisample(10,hdrColor);
        glUniform1i(pBloomDown.u("uRadiant"),10);
        glUniform1i(pBloomDown.u("uNs"),samples);
        glUniform2f(pBloomDown.u("uImage"),width,height);
        glUniform2f(pBloomDown.u("uSub"),neural==null?0:neural.offsetX,neural==null?0:neural.offsetY);
    }
    private boolean jumpV;
    private int oldCloudV,oldOilV,oldWireV,oldSnowV;
    private double oldHourV=-1.;
    // 21 Dec, author. A smooth sweep across midnight is not a camera cut.
    // Sky and direct sunlight still follow every frame. Keep the independent bulb
    // shadow schedule and interpolation history through continuous time travel.
    private boolean timeCut(double step,double limit){
        double wrapped=Math.min(step,24-step);
        return wrapped>(watch!=null&&watch.state.phase>0?.75:limit);
    }
    private void clockCutV(){
        boolean changed = GarlandPalette.begin(GarlandProgram.mode());
        jumpV=changed;
        if(!cycle()){oldHourV=-1.;return;}
        double hour=dayV.hour(),step=Math.abs(hour-oldHourV);
        int snow=dayV.snow(),cloud=dayV.cloud(),oil=dayV.oil(),string=dayV.string();
        jumpV=changed || oldHourV<0 || timeCut(step,.10) || Math.abs(oldCloudV-cloud)>8
                  ||Math.abs(oldSnowV-snow)>8||Math.abs(oldOilV-oil)>10||Math.abs(oldWireV-string)>10;
        if(jumpV&&neural!=null)neural.invalidate();
        oldHourV=hour;oldCloudV=cloud;oldSnowV=snow;oldOilV=oil;oldWireV=string;
    }


// Author 15 Dec 2026. More change near an opening than in the held menu shot.
    // The cord keeps the original 24 independently refreshed cube maps.
    private final boolean[] litDueVI=new boolean[LAMPS];
    private final float[] priorBulbsVI=new float[4*LAMPS],atVI=new float[LAMPS];
    private final FloatBuffer originsVI=BufferUtils.createFloatBuffer(4*LAMPS);
    private float oldVI=-10,contactVI=-10,sillsVI=-10,bounceVI=-10,lastDoorVI=-1;
    private int clockVI,oldSizeVI,oldLampsVI,lastSnowVI,lastCloudVI,lastOilVI,lastStringVI;
    private double lastHourVI;
    private boolean refreshVI,contactDueVI,sillsDueVI,bounceDueVI,subsetVI,fastVI,cacheVI;
    private float periodVI;
    // Benchmarking: isolate the three independent savings on identical takes.
    public int isolateVI;
    private void planVI(float t,float dt,float gust){
        boolean fast=economise();
        boolean jump=fast&&(timeCut(Math.abs(dayV.hour()-lastHourVI),.017)||lastCloudVI!=dayV.cloud()||
                lastStringVI!=dayV.string()||lastOilVI!=dayV.oil()||lastSnowVI!=dayV.snow());
        refreshVI=fast&&(!fastVI||cutIV||jump||timeReversedVI(t)||width!=oldSizeVI);
        oldVI=t;oldSizeVI=width;fastVI=fast;
        lastHourVI=dayV.hour();lastCloudVI=dayV.cloud();lastSnowVI=dayV.snow();
        lastStringVI=dayV.string();lastOilVI=dayV.oil();
        float door=life.doorLetsIn(t,gust);
        boolean swing=Math.abs(door-lastDoorVI)>.014;
        boolean now=!fast||refreshVI;
        if(!fast){contactDueVI=sillsDueVI=bounceDueVI=true;cacheVI=false;return;}
        clockVI++;
        periodVI=gust>.78f||swing?.044f:.086f;
        boolean close=grip!=null||bottleGone||pencilGone;
        contactDueVI=now||close||t-contactVI>=(walking?.038f:.067f);
        sillsDueVI=now||swing||t-sillsVI>=(gust>.6f?.034f:.068f)||!contactDueVI&&t-sillsVI>.051f;
        bounceDueVI=now||swing||Math.abs(garlandNow-lightIV)>.004||t-bounceVI>=(gust>.76f?.028f:.049f);
        if(contactDueVI)contactVI=t;
        if(sillsDueVI){sillsVI=t;lastDoorVI=door;}
        if(bounceDueVI)bounceVI=t;
        cacheVI=hasRetainedVI&&grip==null&&wirePowerV>.01f;
        if((isolateVI&1)!=0)cacheVI=false;
        if((isolateVI&2)!=0)refreshVI=true;
        if((isolateVI&4)!=0)contactDueVI=sillsDueVI=bounceDueVI=true;
    }
    private boolean timeReversedVI(float t){return t<oldVI||t-oldVI>.135f;}
    private void planPointVI(float t){
        subsetVI=fastVI&&!refreshVI&&oldLampsVI==lightsActive&&(isolateVI&8)==0;
        oldLampsVI=lightsActive;
        if(!subsetVI)glClear(GL_DEPTH_BUFFER_BIT);
        else glEnable(GL_SCISSOR_TEST);
        int stride=periodVI<.06f?3:6;
        for(int i=1;i<lightsActive;i++){
            int b=i*4;
            float dx=positions[b]-priorBulbsVI[b],dy=positions[b+1]-priorBulbsVI[b+1],dz=positions[b+2]-priorBulbsVI[b+2];
            float age=t-atVI[i];
            boolean update=!subsetVI||age>=periodVI||((i+clockVI)%stride==0&&age>=periodVI*.22f)||
                dx*dx+dy*dy+dz*dz>.000049f;
            litDueVI[i]=update;
            if(update){
                if(subsetVI){
                    glScissor(6*((i-1)%3)*FACE,OIL+(i-1)/3*FACE,6*FACE,FACE);
                    glClear(GL_DEPTH_BUFFER_BIT);
                }
                atVI[i]=t;
                System.arraycopy(positions,b,priorBulbsVI,b,4);
            }
        }
        if(subsetVI)glDisable(GL_SCISSOR_TEST);
        if(winter()){
            // A depth map is measured from the bulb position at capture.
            // The incident light still follows the moving bulb each frame.
            System.arraycopy(positions,0,priorBulbsVI,0,4);
            originsVI.clear();originsVI.put(priorBulbsVI).flip();
        }
    }


// Only in the unmoving menu: store the *light* from the 24 bulbs, split
    // into diffuse and glossy. Never recycle resolved colour, depth, normals,
    // snow, motion, post effects or the animated props. Depth/normal guards
    // reject new coverage even under subpixel sampling.
    private int atlasVI,tableVI,zTableVI,tableWidthVI,tableHeightVI;
    private static final float MOBILE_SCALE=.5f;
    private static final int LIGHT_AREA=1660000;
    private Program relightVI;
    private final Matrix4f fixedVI=new Matrix4f();
    private final ArrayList<Program> extraVI=new ArrayList<>();
    private boolean hasRetainedVI,sixthActive,wroteVI;
    private int bandVI;
    private final Matrix4f priorViewVI=new Matrix4f();
    private float prevZoomVI;
    private void pairVI(Program live,String v,String f)throws IOException{
        String name="snowbound-"+live.frag;
        shaderText.put(name,f);
        Program replacement=program(v,name);
        extraVI.add(live); extraVI.add(replacement);
        bindClock(replacement);
    }
    private void swapProgramsVI(){
        for(int i=0;i<extraVI.size();i+=2){
            Program a=extraVI.get(i),b=extraVI.get(i+1);
            int k=a.id;a.id=b.id;b.id=k;
            var u=a.uniforms;a.uniforms=b.uniforms;b.uniforms=u;
        }
        sixthActive=!sixthActive;
    }
    private void modeVI(){
        if(!winter()&&sixthActive)swapProgramsVI();
    }
    private void releaseVI(){
        freeActorsT();
        releaseHitsT();
        freeVariantsT();
        if(streetPass!=null){glDeleteProgram(streetPass.id);streetPass=null;}
        if(streetEarly!=null){glDeleteProgram(streetEarly.id);streetEarly=null;}
        if(sixthActive)swapProgramsVI();
        for(int i=1;i<extraVI.size();i+=2)glDeleteProgram(extraVI.get(i).id);
        extraVI.clear();
        deleteSnowVI();
        if(turbulenceVI!=0)glDeleteTextures(turbulenceVI);
        releaseFieldVI();
        if(relightVI!=null)glDeleteProgram(relightVI.id);
    }
    private void dropVI(){
        fastVI=false;cacheVI=false;wroteVI=false;
        mistWidthVI=mistHeightVI=0;
        if(atlasVI!=0){glDeleteFramebuffers(tableVI);glDeleteTextures(atlasVI);glDeleteTextures(zTableVI);}
        atlasVI=tableVI=zTableVI=0;
    }
    private void installVI()throws IOException{
        int slots=glGetInteger(GL_MAX_TEXTURE_IMAGE_UNITS);
        hasRetainedVI=slots>=18;
        String fs=shaderText.get("cycle-"+roomIV.frag);
        // VI shades the cord (1..24) only. No area-light search in the empty slot.
        fs=spanV(fs,"float visibilityIII(","vec3 glassPool(",
            "float visibilityIII(vec3 p,vec3 n,int i,float nl,float d2){\n"+
            "    return bulbVisibility(p+n*.00052,i,nl);\n}\n");
        fs=patchIV(fs,"float bulbVisibility(vec3 p,int i,float nl){",
              "uniform vec4 uOrigin6[25];\nfloat bulbVisibility(vec3 p,int i,float nl){");
        fs=patchIV(fs,"vec3 q=cubeTile(i,p-uAt[i].xyz,lo,hi,s);\n    float far=uAt[i].w;",
              "vec3 q=cubeTile(i,p-uOrigin6[i].xyz,lo,hi,s);\n    float far=uAt[i].w;");
        String napVert=patchIV(foldedSheets(crestVI(roomIV.vert)),"void main()",
            "layout(location=6) in vec4 aNap6; out vec4 vNap6; void main()");
        shaderText.put("drift6.vert",patchIV(napVert,"vUv = aUv;","vNap6=aNap6; vUv = aUv;"));
        if(hasRetainedVI){
            fs=patchIV(fs,"void main()",sixth("retained.glsl").split("vec4 cached6",2)[0]+studyText("light_grid.glsl")+"\nvoid main()");
            int p=fs.indexOf("        int start=1,stop=uCount;");
            int q=fs.indexOf("        vec3 edgeColour=",p);
            int end=fs.indexOf("    }\n    if(enabled(THIN)){",q);
            if(p<0||q<0||end<0)throw new IllegalStateException("VI lights");
            String loop=fs.substring(q,end);
            String calc=fs.substring(0,fs.indexOf("void main()"))
                .replace("out vec4 fragColor;","layout(location=0) out vec4 illuminance6;\nlayout(location=1) out vec4 specular6;");
            int grain=fs.indexOf("// The two worn table tops");
            int grainEnd=fs.indexOf("// Continuation of the real room fragment",grain);
            if(grain<0||grainEnd<=grain)throw new IOException("Missing tabletop material");
            calc+=jointsVI()+sixth("relight.glsl")
                .replace("/* TABLE */",fs.substring(grain,grainEnd)).replace("/* LIGHT_LOOP */",loop);
            shaderText.put("relight6.frag",calc);
            relightVI=program("drift6.vert","relight6.frag");
            bindClock(relightVI);
            fs=patchIV(fs,"int start=1,stop=uCount;",
                "int start=1,stop=uCount;\n"+
                "        if(useTable6&&!uYard&&!(metres.z< -7.61&&metres.y>2.01&&metres.y<3.12)){\n"+
                "            vec3 gloss;vec4 indirect=cached6(normal,gloss);\n"+
                "            if(indirect.a>.001){light+=indirect.rgb;shine+=gloss;stop=1;}\n"+
                "        }\n");
        }
        snowProgramsVI(fs);
        spindriftVI();
        // VI surface
        fs=patchIV(fs,"vec4 tex=vFinish>=20?vec4(1.):texture(uTexture,vUv);",
            "vec2 printUV=vUv; bool backPrint=(vFinish==30||vFinish==34)&&!gl_FrontFacing; if(backPrint)"+
            "printUV.x=(2.*floor(vUv.x*8.)+1.)/8.-vUv.x;"+
            "vec4 tex=(vFinish>=20&&vFinish<30)||vFinish>=40?vec4(1.):texture(uTexture,printUV);"+
            "if(backPrint)tex.a=texture(uTexture,vUv).a;");
        fs=patchIV(fs,"fittings5(finish,albedo,metres,normal,footprint,wear4);",
            "fittings5(finish,albedo,metres,normal,footprint,wear4);\n"+
            "    if(vFinish>=30&&vFinish<=34){\n"+
            "       float lint=tableIV(vUv*vec2(912.,819.))-.5;\n"+
            "       bool tin=vFinish==32;bool foil6=vFinish==34&&vTint.a>.5;bool film=vFinish==31||foil6;\n"+
            "       finish.rough=tin?.303:film?.283+.16*lint:.813;\n"+
            "       finish.metal=tin?.6:foil6?.433:0.;\n"+
            "       finish.coat=tin?.63:film?.49:.027;\n"+
            "       finish.velvet=vFinish==30?.173:0.;\n"+
            "       finish.n=normalize(normal+vec3(lint,.0,-lint)*(film?.164:.047));\n"+
            "       albedo*=1.+lint*.168;\n"+
            "       if(film||vFinish==30)light+=sky5.rgb*(film?.092:.039)*(.35+abs(dot(normal,view)));\n"+
            "    }\n");
        accumulationVI(slots,fs);
    }
    private void makeTableVI(int w,int h){
        tableWidthVI=w;tableHeightVI=h;
        glActiveTexture(GL_TEXTURE0+16);
        atlasVI=glGenTextures();
        glBindTexture(GL_TEXTURE_2D_ARRAY,atlasVI);
        glTexImage3D(GL_TEXTURE_2D_ARRAY,0,GL_RGBA16F,w,h,2,0,GL_RGBA,GL_HALF_FLOAT,(ByteBuffer)null);
        glTexParameteri(GL_TEXTURE_2D_ARRAY,GL_TEXTURE_MIN_FILTER,GL_NEAREST);
        glTexParameteri(GL_TEXTURE_2D_ARRAY,GL_TEXTURE_MAG_FILTER,GL_NEAREST);
        glBindTexture(GL_TEXTURE_2D_ARRAY,0);
        zTableVI=target(GL_DEPTH_COMPONENT32F,w,h,GL_DEPTH_COMPONENT,GL_FLOAT,GL_NEAREST);
        tableVI=glGenFramebuffers();
        glBindFramebuffer(GL_FRAMEBUFFER,tableVI);
        for(int i=0;i<2;i++)glFramebufferTextureLayer(GL_FRAMEBUFFER,GL_COLOR_ATTACHMENT0+i,atlasVI,0,i);
        glFramebufferTexture2D(GL_FRAMEBUFFER,GL_DEPTH_ATTACHMENT,GL_TEXTURE_2D,zTableVI,0);
        glDrawBuffers(new int[]{GL_COLOR_ATTACHMENT0,GL_COLOR_ATTACHMENT1});
        check("retained wire lighting");
    }
    // 21 Dec 2026, author. With a changing camera a full second rendering
    // of the room is dearer than evaluating all 24 bulbs directly at the
    // shaded pixel below this footprint. Static views reuse bands, walking
    // has its own smaller field. Do not treat projection jitter as motion.
    private int quietViewsVI;
    private void relightVI(){
        if(!cacheVI||lightsActive<=1){wroteVI=false;quietViewsVI=0;return;}
        boolean same=view.equals(priorViewVI)&&proj.m11()==prevZoomVI;
        if(!walking&&tune(STATIONARY)&&width*(long)height<=3_686_400L){
            quietViewsVI=same?Math.min(3,quietViewsVI+1):0;
            if(quietViewsVI<3){
                priorViewVI.set(view);
                prevZoomVI=proj.m11();
                wroteVI=false;
                return;
            }
        }else quietViewsVI=0;
        // Full pixel density at rest. In a walk only the incident *bulb*
        // contribution runs on a coarser grid, refreshed in full every frame.
        // For higher resolutions bound the size of the light field. Depth
        // and material stay native. Weak support uses a dimmer nearby contribution.
        float scale=Math.min(walking?MOBILE_SCALE:1f,(float)Math.sqrt(LIGHT_AREA/(width*(double)height)));
        int w=Math.max(1,Math.round(width*scale)),h=Math.max(1,Math.round(height*scale));
        if(atlasVI!=0&&(w!=tableWidthVI||h!=tableHeightVI)){
            glDeleteFramebuffers(tableVI);glDeleteTextures(atlasVI);glDeleteTextures(zTableVI);
            atlasVI=0;wroteVI=false;
        }
        boolean valid=!walking&&wroteVI&&!refreshVI&&same
                &&Math.abs(lightIV-garlandNow)<.004f;
        if(atlasVI==0)makeTableVI(w,h);
        else glBindFramebuffer(GL_FRAMEBUFFER,tableVI);
        glViewport(0,0,w,h);
        int rowT=0,endT=h;
        if(valid){
            // Advance in time, not presentation frames. A slower machine
            // refreshes wider bands rather than showing an old colour wash.
            int rows=Math.max((h+7)/8,(int)Math.ceil(h*deltaVI/periodVI));
            int y=bandVI,stop=y+rows;
            if(stop+rows/4>=h)stop=h;
            glEnable(GL_SCISSOR_TEST);glScissor(0,y,w,stop-y);
            rowT=y;endT=stop;
            bandVI=stop==h?0:stop;
        }else bandVI=0;
        glDisable(GL_BLEND);glEnable(GL_DEPTH_TEST);glDepthMask(true);glDepthFunc(GL_LESS);
        glClearBufferfv(GL_COLOR,0,clearDark);glClearBufferfv(GL_COLOR,1,clearDark);
        fixedVI.set(proj).m20(0).m21(0).mul(view);
        boolean reuseZ=valid&&tune(STATIONARY)&&grip==null;
        boolean needZ=true;
        if(reuseZ){
            crestPixelsT.clear();crestPixelsT.append(fixedVI,crestT,w,h,4,4);
            RectT z=crestPixelsT;int from=Math.max(rowT,z.y),to=Math.min(endT,z.Y);
            needZ=!z.empty()&&from<to;
            if(needZ)glScissor(z.x,from,z.X-z.x,to-from);
        }
        if(needZ)glClear(GL_DEPTH_BUFFER_BIT);
        for(int step=needZ?0:1;step<2;step++){
            if(step==1&&reuseZ&&needZ)glScissor(0,rowT,w,endT-rowT);
            Program p=step==0?zBankVI:relightVI;
            glColorMask(step==1,step==1,step==1,step==1);
            if(step==1){
                glDepthFunc(GL_LEQUAL);
                if(lightPassT)glDepthMask(false);
            }
            useRoom(p);
            sendFieldVI(p);
            uniform(p.u("uViewProj"),fixedVI);
            uniform(p.u("uModel"),identity);
            uniform3(p.u("uNormalMat"),identity3);
            if(step==1){
                stageRoom(p);feed(p,15,grainTileIV,"uGrainIV");
                glUniform1i(p.u("uPenumbra"),14);
                glUniform1i(p.u("uRooms"),10);
                glUniform1i(p.u("uPlan"),featuresIV);
            }
            boolean solid=step==0&&surfacesT;
            int current=p.id;
            if(solid){solidEyeT(fixedVI);current=zSolidT.id;}
            for(int j=0;j<still.size();j++){
                Part part=still.get(j);
                if(part.glass||part.outside)continue;
                if(solid){
                    int next=part.depthSolidT?zSolidT.id:p.id;
                    if(next!=current){glUseProgram(next);current=next;}
                }
                if(haveListsT&&part.batchesT!=null){
                    if(part.batchesT.submitted!=0){
                        bindTexture(12,part.textureId);glBindVertexArray(part.vao);
                        drawListT(part);
                    }
                    continue;
                }
                bindTexture(12,part.textureId);glBindVertexArray(part.vao);
                if(part.serviceCount!=0)glBindBuffer(GL_ELEMENT_ARRAY_BUFFER,part.serviceIndex);
                glDrawElements(GL_TRIANGLES,part.indexCount-part.serviceCount,GL_UNSIGNED_INT,0L);
                if(part.serviceCount!=0)glBindBuffer(GL_ELEMENT_ARRAY_BUFFER,part.ibo);
            }
        }
        if(lightPassT)glDepthMask(true);
        if(valid)glDisable(GL_SCISSOR_TEST);
        priorViewVI.set(view);
        prevZoomVI=proj.m11();
        wroteVI=true;
    }
    private void roomBeginVI(){
        sendFieldVI(roomIV);
        if(!hasRetainedVI)return;
        glUniform1i(roomIV.u("illum6"),16);
        glUniform1i(roomIV.u("useTable6"),wroteVI?1:0);
        if(!wroteVI)return;
        glActiveTexture(GL_TEXTURE0+16);
        glBindTexture(GL_TEXTURE_2D_ARRAY,atlasVI);
        glUniform2f(roomIV.u("shadeScale6"),tableWidthVI/(float)width,tableHeightVI/(float)height);
        glUniform2f(roomIV.u("center6"),-.5f*proj.m20()*width,-.5f*proj.m21()*height);
    }
    private void roomEndVI(){
        glUniform1i(roomIV.u("uCanSettle6"),0);
        if(!wroteVI)return;
        glActiveTexture(GL_TEXTURE0+16);
        glBindTexture(GL_TEXTURE_2D_ARRAY,0);
        glUniform1i(roomIV.u("useTable6"),0);
    }


// Author 15 Dec 2026. Instanced snow and spindrift, and a matching
    // motion/depth pass for the opaque cores only. Wisps never hide the room.
    private Program snowColourVI,snowVectorVI;
    private int snowVaoVI,snowBufferVI;
    private void snowProgramsVI(String room)throws IOException{
        int q=room.indexOf("vec3 cubeTile("),end=room.indexOf("// Use the measured separation",q);
        if(q<0||end<=q)throw new IOException("Point shadow format for the snow");
        String vertex=skyHeaderV(sixth("flakes.vert")).replace("/* TILE */",room.substring(q,end));
        String fragment=sixth("flakes.frag");
        for(int step=0;step<2;step++){
            boolean mv=step==1;
            String name=mv?"shutter6":"flakes6";
            String switcher="#version 330 core\n"+(mv?"#define VELOCITY 1\n":"");
            shaderText.put(name+".vert",vertex.replace("#version 330 core\n",switcher));
            shaderText.put(name+".frag",fragment.replace("#version 330 core\n",switcher));
            Program p=program(name+".vert",name+".frag");
            bindClock(p);
            if(mv)snowVectorVI=p;else snowColourVI=p;
        }
        snowVaoVI=glGenVertexArrays();glBindVertexArray(snowVaoVI);
        snowBufferVI=glGenBuffers();allBuffers.add(snowBufferVI);
        glBindBuffer(GL_ARRAY_BUFFER,snowBufferVI);
        glBufferData(GL_ARRAY_BUFFER,Blizzard.CAP*Blizzard.STRIDE*4L,GL_STREAM_DRAW);
        for(int k=0;k<3;k++){
            glEnableVertexAttribArray(k);
            glVertexAttribPointer(k,4,GL_FLOAT,false,Blizzard.STRIDE*4,16L*k);
            glVertexAttribDivisor(k,1);
        }
        glBindVertexArray(0);
        // Keep the outside curtain but shorten its shutter and break its
        // uniform tilt: the larger crystals fall more slowly past the openings.
        String outside=shaderText.get(pSnow.vert)
            .replace("0.012 + 0.012 * uWindNow","0.003 + (0.001 + 0.003 * h.y) * uWindNow")
            .replace("4.2, -1.2, 1.1","3.49 + h.z * 1.11, -1.63 + h.x * 1.07, 1.28")
            .replace("0.009 + 0.016 * h.x","0.0069 + 0.022 * h.x*h.x");
        outside=outside.replace("vec2 sa = a.xy", """
            vec3 border=min(p-from,from+size-p);
            vAlpha*=smoothstep(.0,.51,border.x)*smoothstep(.0,.32,border.y)
                     * smoothstep(.0,.73,p.z+21.)*smoothstep(.0,.071,-8.15-p.z);
            vec2 sa = a.xy""");
        shaderText.put("groundfall6.vert",outside);
        pairVI(pSnow,"groundfall6.vert",shaderText.get("cycle-"+pSnow.frag));
    }
    private void deleteSnowVI(){
        if(snowVaoVI!=0)glDeleteVertexArrays(snowVaoVI);
        if(snowColourVI!=null)glDeleteProgram(snowColourVI.id);
        if(snowVectorVI!=null)glDeleteProgram(snowVectorVI.id);
    }
    private void flakesVI(boolean vectors){
        if(!vectors)snowVI.pack(viewProj,height*.5f*proj.m11());
        if(snowVI.visible==0)return;
        Program p=vectors?snowVectorVI:snowColourVI;
        glBindVertexArray(snowVaoVI);
        glUseProgram(p.id);
        uniform(p.u("uViewProj"),viewProj);
        glUniform2f(p.u("uScreen"),width,height);
        glUniform1f(p.u("uProjY"),proj.m11());
        if(vectors){
            glUniform1f(p.u("uStep"),deltaVI);
            uniform(p.u("uHistory"),neural.previous);
            velocityCommon(p);
        }else{
            glBindBuffer(GL_ARRAY_BUFFER,snowBufferVI);
            glBufferData(GL_ARRAY_BUFFER,Blizzard.CAP*Blizzard.STRIDE*4L,GL_STREAM_DRAW);
            glBufferSubData(GL_ARRAY_BUFFER,0,snowVI.sprites);
            glDisable(GL_DEPTH_TEST);glDepthMask(false);
            glEnable(GL_BLEND);
            glBlendFuncSeparate(GL_SRC_ALPHA,GL_ONE_MINUS_SRC_ALPHA,GL_ZERO,GL_ONE);
            glFramebufferTexture2D(GL_FRAMEBUFFER,GL_DEPTH_ATTACHMENT,GL_TEXTURE_2D,0,0);
            stageLights(p);
            uniform(p.u("uLightViewProj"),lightMatrix);
            feed(p,9,shadowNow,"uShadow");
            feed(p,15,grainTileIV,"uGrain");
            feed(p,11,depthTex,"uScene");
            glUniform2f(p.u("uRange"),NEAR,FAR);
        }
        glDrawArraysInstanced(GL_TRIANGLE_STRIP,0,4,snowVI.visible);
        if(snowVI.detailed>0)glDrawArraysInstanced(GL_TRIANGLE_STRIP,4,4,snowVI.detailed);
        if(!vectors){
            bindTexture(11,0);
            glFramebufferTexture2D(GL_FRAMEBUFFER,GL_DEPTH_ATTACHMENT,GL_TEXTURE_2D,depthTex,0);
            glDisable(GL_BLEND);
        }
        glBindVertexArray(noMeshVao);
    }


// The same displaced snow crest in the early Z pass and colour pass.
    private int fieldVI,layerUnitVI;
    private Program zBankVI,zSolidT;

    private void solidEyeT(Matrix4f camera){
        glUseProgram(zSolidT.id);
        uniform(zSolidT.u("uViewProj"),camera);
        uniform(zSolidT.u("uModel"),identity);
        glUniform1i(zSolidT.u("uLayer6"),layerUnitVI);
    }
    private String jointsVI()throws IOException{
        String base=sixth("deposition.glsl");
        return base.substring(0,base.indexOf("float frameIce6("))+studyText("crystals.glsl")+"\n"+studyText("snowpack.glsl");
    }
    private float frostVI,biasFrost;
    // The scene has no outdoor thermometer. Estimate cold at the jamb from
    // daylight, exposure to clear sun, drifting snow and incoming winter air.
    private void chill(float dt,boolean start){
        float cold=1f-dayV.day*(.176f+.254f*dayV.clear);
        float drive=windVI.flakes*(.61f+.39f*windVI.source);
        float goal=windVI.cover()*.01f*(.14f+.86f*drive)*cold;
        float rate=start?.46f:Math.min(1f,dt*(goal>frostVI?.059f:.041f));
        frostVI+=(goal-frostVI)*rate;
        biasFrost+=(Math.max(-1f,Math.min(1f,windVI.cross*1.67f))-biasFrost)*rate;
    }
    private String crestVI(String vertex)throws IOException{
        String v=shaderText.get(vertex);
        v=patchIV(v,"void main()","uniform sampler2D uLayer6;\nvoid main()");
        return patchIV(v,"vec4 w = uModel * vec4(p, 1.0);",
            "vec4 w = uModel * vec4(p, 1.0);\n"+
            "if(int(aFinish)==10 && w.z*1.22 < -5.32 && w.y*1.22<.65 && w.z*1.22> -8.001){\n"+
            " vec2 uv=clamp((w.xz*1.22+vec2(6.,8.))*20.,vec2(.5),vec2(239.5))/vec2(textureSize(uLayer6,0));\n"+
            " w.y+=textureLod(uLayer6,uv,0.).a*(.2/1.22)*step(.002,w.y);\n"+
            "}\n");
    }
    private void accumulationVI(int slots,String fs)throws IOException{
        layerUnitVI=slots>=18?17:slots>=17?16:15;
        if(layerUnitVI==15){
            // GL 3.3 guarantees only sixteen fragment samplers. Compute the
            // identical tile interpolation in registers on that path.
            int k=fs.indexOf("uniform sampler2D uGrainIV;");
            int n=fs.indexOf("float field4(vec2 v){",k);
            if(k<0||n<=k)throw new IOException("Missing relief tile");
            fs=fs.substring(0,k)+
                "float tile6(vec2 p){p=mod(p+512.,1024.)-512.;vec3 q=fract(p.xyx*vec3(.1031,.103,.0973));"+
                "q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}\n"+
                "float tableIV(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);"+
                "return mix(mix(tile6(i),tile6(i+vec2(1,0)),f.x),mix(tile6(i+vec2(0,1)),tile6(i+vec2(1,1)),f.x),f.y);}\n"+
                fs.substring(n);
        }
        fs=patchIV(fs,"void main()",jointsVI()+"\nvoid main()");
        fs=patchIV(fs,"fittings5(finish,albedo,metres,normal,footprint,wear4);",
                      "fittings5(finish,albedo,metres,normal,footprint,wear4);\n"+
                      "    float layer6=deposit6(finish,albedo,metres,normal,footprint);");
        fs=patchIV(fs,"vec3 result=(albedo*light+shine)*occ+albedo*uEmit+sign5(metres,view,albedo);",
            "vec3 result=(albedo*light+shine)*occ+albedo*uEmit+sign5(metres,view,albedo);\n"+
            "    result+=layer6*(.005+.038*sky5.rgb)*occ;\n"+studyText("spark.glsl"));
        fs=patchIV(fs,"if(vFinish==10&&metres.z< -5.85&&metres.y<.59)","if((vFinish==10||layer6>.0)&&metres.z< -5.32&&metres.y<.59)");
        fs=patchIV(fs,"result/=1.+.87*max(result.r,max(result.g,result.b));","result/=1.+.78*layer6*max(result.r,max(result.g,result.b));");
        fs=noCard(fs);
        pairVI(roomIV,"drift6.vert",fs);
        installVariantsT(fs);
        installStreet(fs);
        installHitsT();
        prepareActorsT();
        shaderText.put("height6.vert",foldedSheets(crestVI(depthII.vert)));
        zBankVI=program("height6.vert",depthII.frag);
        zSolidT=installIV("solid-depth","height6.vert","#version 330 core\nvoid main(){}\n");
        String pane=shaderText.get("cycle-"+glassIV.frag);
        pane=spanV(pane,"vec4 iceIV(","void main()",
            "vec4 iceIV(vec4 pane,vec3 p,vec3 n,vec3 v){return pane;}\n");
        pane=patchIV(pane,"void main()",studyText("shards.glsl")+"\nvoid main()");
        pane=patchIV(pane,"fragColor=iceIV(","fragColor=rim6(iceIV(");
        pane=patchIV(pane,"vWorld*1.22,n,v);","vWorld*1.22,n,v),vWorld*1.22);");
        pairVI(glassIV,glassIV.vert,pane);
    }
    private void sendFieldVI(Program p){
        if(fieldVI==0){
            glActiveTexture(GL_TEXTURE0+layerUnitVI);
            fieldVI=target(GL_RGBA8,BarShelter.W,4*BarShelter.D+BarRime.H,GL_RGBA,GL_UNSIGNED_BYTE,GL_LINEAR);
            glTexSubImage2D(GL_TEXTURE_2D,0,0,BarShelter.D,BarRime.W,BarRime.H,GL_RGBA,GL_UNSIGNED_BYTE,BarRime.grow());
            glTexSubImage2D(GL_TEXTURE_2D,0,0,BarShelter.D+BarRime.H,BarShelter.W,BarShelter.D,GL_RED,GL_UNSIGNED_BYTE,SnowBanks.fringe(snowVI.map));
            snowVI.uploaded=-1;
        }
        feed(p,layerUnitVI,fieldVI,"uLayer6");
        if(snowVI.uploaded!=snowVI.revision){
            glTexSubImage2D(GL_TEXTURE_2D,0,0,0,BarShelter.W,BarShelter.D,GL_RGBA,GL_UNSIGNED_BYTE,snowVI.field);
            glTexSubImage2D(GL_TEXTURE_2D,0,0,2*BarShelter.D+BarRime.H,BarShelter.W,2*BarShelter.D,GL_RGBA,GL_UNSIGNED_BYTE,snowVI.shelves);
            snowVI.uploaded=snowVI.revision;
        }
        if(p==roomIV||p==relightVI){
            glUniform4f(p.u("uSheet6"),sourceSnow,targetSnow,paperWet,0);
            glUniform1f(p.u("uRime6"),frostVI);
            glUniform1f(p.u("uDriftBias"),biasFrost);
            glUniform1f(p.u("uBank6"),windVI.cover()*.01f);
            glUniform1i(p.u("uCanSettle6"),1);
        }
    }
    private void releaseFieldVI(){
        if(zBankVI!=null)glDeleteProgram(zBankVI.id);
        if(zSolidT!=null)glDeleteProgram(zSolidT.id);
        if(fieldVI!=0)glDeleteTextures(fieldVI);
        fieldVI=0;
    }


// Author 15 Dec 2026. A single upload and draw for all the loose objects.
    private WindModel debrisVI;
    private void buildLitterVI(){
        textures.put(WindModel.PRINT,winterFiles.paper());
        Vector3f corner=new Vector3f();
        for(Part p:moving){
            if(p.moves!=PAPER||p.base.m31()>.045f*U||p.size==0)continue;
            WindLitter.Sheet s=new WindLitter.Sheet();
            for(int i=0;i<p.size;i+=STRIDE){
                corner.set(p.data[i],p.data[i+1],p.data[i+2]);
                p.base.transformPosition(corner).mul(1/U);
                s.x0=Math.min(s.x0,corner.x);s.x1=Math.max(s.x1,corner.x);
                s.z0=Math.min(s.z0,corner.z);s.z1=Math.max(s.z1,corner.z);
                s.top=Math.max(s.top,corner.y);
            }
            s.middle=BarShelter.cell((s.x0+s.x1)*.5f,(s.z0+s.z1)*.5f);
            p.paperVI=s;
            looseVI.sheets.add(s);
            BarShelter grid=snowVI.map;
            for(int k=0;k<BarShelter.S;k++)if(s.outside(BarShelter.midX(k),BarShelter.midZ(k))<=.025f)
                grid.liner[k]=Math.max(grid.liner[k],s.top);
        }
        debrisVI=new WindModel(looseVI);
        moving.add(debrisVI.part);
    }
    private void moveLitterVI(float dt,float door){
        looseVI.step(windVI,door,dt);
        if(looseVI.dirty){
            looseVI.recycle(viewProj);
            debrisVI.pack(looseVI);
            Part m=debrisVI.part;
            if(!m.hidden){
                glBindBuffer(GL_ARRAY_BUFFER,m.vbo);
                glBufferData(GL_ARRAY_BUFFER,m.size*4L,GL_STREAM_DRAW);
                glBufferSubData(GL_ARRAY_BUFFER,0,debrisVI.upload);
            }
        }
        mark("litter");
    }
    private boolean shadowDebrisVI(float x,float y,float z,float range,int face){
        for(int k=0;k<looseVI.count;k++){
            WindLitter.Body q=looseVI.pieces[k];
            if(q.present&&intersects(q.x*U-x,q.y*U-y,q.z*U-z,Math.max(q.width,q.length)*U*.97f,range,face))return true;
        }
        return false;
    }
    public String looseStatsVI(){
        return String.format("LITTER count=%d flying=%d resting=%d latched=%d entered=%d hit=%d rest=%d clipped=%d freed=%d detached=%d wake=%d rolled=%d bounce=%d dist=%.3f",
            looseVI.count,looseVI.airborne,looseVI.resting,looseVI.latched,looseVI.arrived,looseVI.hits,looseVI.rests,looseVI.snagged,
            looseVI.freed,0,looseVI.wakes,looseVI.rolled,looseVI.rebounds,looseVI.travel);
    }
    public float[] locationVI(int slot){
        WindLitter.Body b=looseVI.pieces[slot];
        return new float[]{b.x,b.y,b.z,b.pitch,b.yaw,b.roll,b.inflation,b.present?1:0};
    }
    public void checkLitterVI(){
        for(int i=0;i<looseVI.count;i++){
            WindLitter.Body b=looseVI.pieces[i];
            if(!b.present)continue;
            if(!Float.isFinite(b.x+b.y+b.z+b.yaw+b.pitch+b.vx+b.vy+b.vz)||
                b.y<-.01f||b.y>3.32f||!b.inBounds()||Math.abs(b.x)>6.05f)
                throw new AssertionError("debris "+i+" "+Arrays.toString(locationVI(i)));
            for(float flex:b.flex)if(!Float.isFinite(flex)||Math.abs(flex)>.184f)throw new AssertionError("fiber excursion "+flex);
        }
        System.out.println(looseStatsVI());
    }

    public void terrain(java.io.DataOutputStream out,java.io.DataOutputStream lining)throws IOException{
            for(int i=0;i<BarShelter.S;i++){
                out.writeLong(snowVI.map.solid[i]);out.writeFloat(snowVI.map.drift[i]);
                out.writeFloat(snowVI.map.lee(i,.105f));out.writeFloat(snowVI.map.lee(i,1.14f));
            }
            for(float f:snowVI.map.liner)lining.writeFloat(f);
            lining.writeInt(looseVI.sheets.size());
            for(WindLitter.Sheet sheet:looseVI.sheets){
                lining.writeFloat(sheet.x0);lining.writeFloat(sheet.x1);lining.writeFloat(sheet.z0);
                lining.writeFloat(sheet.z1);lining.writeFloat(sheet.top);lining.writeInt(sheet.middle);
            }

    }

    public boolean underCanVI(){
        if(looseVI.sheets.size()!=2)throw new AssertionError("floor papers "+looseVI.sheets.size());
        WindLitter.Body can=looseVI.pieces[5];
        for(Part p:moving){
            WindLitter.Sheet s=p.paperVI;
            if(s==null||s.outside(can.x,can.z)>.002f)continue;
            if(p.lift>.00001f||can.y-can.radius<s.top-.001f)
                throw new AssertionError("can and paper "+can.y+" bottom "+(can.y-can.radius)+" top "+s.top+" lift "+p.lift);
            return true;
        }
        return false;
    }


// A 256 KiB noise volume replaces eight hashes per turbulence lookup.
// The screen-space part is continuous and soft, kept separate from the
// sharp full resolution flakes and prop silhouettes. 15 Dec 2026.
    private int turbulenceVI,mistWidthVI,mistHeightVI;
    private static float latticeVI(int k){
        float v=k*.3183099f+.1f;
        return 17*(v-(float)Math.floor(v));
    }
    private void spindriftVI()throws IOException{
        ByteBuffer pattern=BufferUtils.createByteBuffer(64*64*64);
        for(int k=-32;k<32;k++)for(int j=-32;j<32;j++)for(int i=-32;i<32;i++){
            float x=latticeVI(i),y=latticeVI(j),z=latticeVI(k);
            float h=x*y*z*(x+y+z);
            pattern.put((byte)Math.round((h-(int)h)*255));
        }
        pattern.flip();
        glActiveTexture(GL_TEXTURE0+3);
        turbulenceVI=glGenTextures();
        glBindTexture(GL_TEXTURE_3D,turbulenceVI);
        glTexImage3D(GL_TEXTURE_3D,0,GL_R8,64,64,64,0,GL_RED,GL_UNSIGNED_BYTE,pattern);
        glTexParameteri(GL_TEXTURE_3D,GL_TEXTURE_MIN_FILTER,GL_LINEAR);
        glTexParameteri(GL_TEXTURE_3D,GL_TEXTURE_MAG_FILTER,GL_LINEAR);
        glBindTexture(GL_TEXTURE_3D,0);
        String air=shaderText.get("cycle-"+airIV.frag);
        int start=air.indexOf("float noise(vec3 x)"),end=air.indexOf("\n}",start)+2;
        if(start<0||end<=start)throw new IOException("Wind noise lattice");
        air=air.substring(0,start)+
            "uniform sampler3D uNoise6;\nfloat noise(vec3 x){ vec3 i=floor(x),f=fract(x); f=f*f*(3.-2.*f);"+
            "return textureLod(uNoise6,(i+f+32.5)/64.,0.).r; }\n"+air.substring(end);
        air=patchIV(air,"void main()",sixth("gust.glsl")+"\nvoid main()");
        air=patchIV(air,"float smoke=plume(metres);",
            "float smoke=plume(metres);\n"+
            "        if(metres.z<1.6 && uFlurry6.w>.001){\n"+
            "            float powder=powder6(metres,drift(metres,uGust));\n"+
            "            float lit6=step(ls.z-.00016,textureLod(uShadow,ls.xy,0.).x);\n"+
            "            vec3 scatter6=.169*sqrt(max(vec3(.0),sky5.rgb))+.21*sky5.rgb+.263*beam5.rgb*lit6;\n"+
            "            other+=powder*scatter6*trans*(.79+.41*scatter);\n"+
            "            trans*=exp(-powder*stride*.44);\n"+
            "        }");
        pairVI(airIV,airIV.vert,air);
        mistProgramT(air);
    }
    private void setFlurryVI(){
        glActiveTexture(GL_TEXTURE0+3);glBindTexture(GL_TEXTURE_3D,turbulenceVI);
        glUniform1i(airIV.u("uNoise6"),3);
        glUniform1f(airIV.u("uPass6"),windVI.aperture);
        glUniform2f(airIV.u("uTail6"),Math.min(42f,windVI.trailingAge*4.85f),
            windVI.trailingPower*(1-BarWind.ease((windVI.trailingAge-2.71f)/2.3f)));
        glUniform4f(airIV.u("uFlurry6"),windVI.distance(),windVI.cross,windVI.swell(),
            windVI.powder()*.01f*windVI.flakes);
    }
    private void fitHazeVI(int w,int h){
        if(mistWidthVI==0){mistWidthVI=width/2;mistHeightVI=height/2;}
        if(w==mistWidthVI&&h==mistHeightVI)return;
        for(int i=0;i<2;i++){
            bindTexture(8,i==0?airTex:airTex2);
            glTexImage2D(GL_TEXTURE_2D,0,GL_RGBA16F,w,h,0,GL_RGBA,GL_FLOAT,(ByteBuffer)null);
        }
        mistWidthVI=w;mistHeightVI=h;
    }


// Author 15 Dec 2026. VI keeps all five predecessors available.
    private static final int WHITEOUT_VI=1<<25,FULL_VI=WHITEOUT_VI|FULL_V;
    // Author's A/B study. Keep the two renderers on a single simulation clock.
    public boolean tuned=true;
    public int tuneMask=1023;
    private static final int SURFACE=1,VISIBILITY=2,REFRACTION=4,SHADOWS=8,MATERIALS=16,
            MIRRORS=32,TARGETS=64,WEATHER=128,SUBMISSION=256,STATIONARY=512;
    private boolean tune(int flag){return tuned&&winter()&&(tuneMask&flag)!=0;}
    private boolean winter(){return (lighting&WHITEOUT_VI)!=0;}
    boolean ecoShafts;
    public boolean fullVI=false;
    private boolean economise(){return winter()&&!fullVI;}
    private String sixth(String file)throws IOException{
        return winterFiles.text("blizzard",file)+"\n";
    }

    public BarWind windVI=new BarWind();
    private final Blizzard snowVI=new Blizzard();
    private final WindLitter looseVI=new WindLitter(snowVI.map);
    private KnoxBarLife stormLifeVI=new KnoxBarLife();
    private final float[] bendVI=new float[4],speedVI=new float[4];
    private float elapsedVI,deltaVI;
    private void airVI(float dt){
        windVI.advance(dt,dayV);
        stormLifeVI.windVI=windVI;
        elapsedVI+=dt;deltaVI=dt;
        for(int k=0;k<4;k++){
            float z=-7.84f+.94f*k;
            float target=windVI.at(z)*.046f+windVI.surge(z)*.124f*(1.f-.11f*k);
            int steps=1+(int)(dt*60);
            float h=dt/steps;
            for(int i=0;i<steps;i++){
                speedVI[k]+=h*((target-bendVI[k])*23-2.67f*speedVI[k]);
                bendVI[k]+=h*speedVI[k];
            }
        }
    }
    public void resetWeatherVI(){
        windVI=new BarWind(seed);snowVI.reset(seed);looseVI.reset(seed);stormLifeVI=new KnoxBarLife();
        elapsedVI=deltaVI=frostVI=biasFrost=0;
        Arrays.fill(speedVI,0);Arrays.fill(bendVI,0);
    }
    public String statsVI(){
        return String.format("WINTER live=%d visible=%d emitted=%d landed=%d blocked=%d resting=%d eroded=%d shed=%d back=%d mist=%d dropped=%d rise=%.3f mean=%.3f gusts=%d",
            snowVI.live,snowVI.visible,snowVI.emitted,snowVI.landed,snowVI.blocked,snowVI.settled,snowVI.eroded,snowVI.shed,snowVI.back,snowVI.clouds,snowVI.skipped,snowVI.peak,snowVI.mean,windVI.fronts());
    }

    // The following entry points are used by the standalone offline checks only.
    public void advanceCheckVI(int ticks,float time){
        if(!winter())throw new IllegalStateException("winter study required");
        float h=1f/60f;
        for(int i=0;i<ticks;i++){
            airVI(h);
            float now=time+h*(i+1);
            stormLifeVI.step(h,now,emberNow,mouths);
            float door=stormLifeVI.doorLetsIn(now,windVI.source);
            snowVI.tuned=tune(WEATHER);
            snowVI.step(windVI,door,h,dayV.day);
            chill(h,false);
            looseVI.step(windVI,door,h);
        }
        stepTime=time+h*ticks;
    }
    public void checkWeatherVI(boolean dry){
        Blizzard b=snowVI;
        if(!Float.isFinite(b.mean)||b.peak>.161f||b.live>Blizzard.CAP||b.visible>b.live)throw new AssertionError(statsVI());
        if(dry){
            if(b.live!=0||b.mean>.0001f)throw new AssertionError("calm with precipitation and cover off "+statsVI());
            return;
        }
        int cells=0,wet=0,base=0,dust=0,shelter=0;
        float max=0;
        for(int i=0;i<BarShelter.S;i++){
            if(!Float.isFinite(b.map.extra[i])||b.map.extra[i]<0)throw new AssertionError("invalid drift");
            if(b.map.drift[i]>.01f)base++;
            if((b.field.get(4*i+2)&255)>0)wet++;
            if((b.field.get(4*i+1)&255)>0)dust++;
            if(b.map.lee(i,.1f)<.2f)shelter++;
            if(b.map.solid[i]!=0)cells++;
            max=Math.max(max,b.map.extra[i]);
        }
        System.out.printf("CHECK terrain solid=%d sheltered=%d existing=%d additional=%.4f wet=%d table=%d %s%n",
                cells,shelter,base,max,wet,dust,statsVI());
        if(b.crossings<500||b.crossings>b.outsideStarts)throw new AssertionError("exterior arrivals");
        System.out.println("APPROACH hidden="+b.outsideStarts+" reached="+b.crossings+" deferred="+b.diverted);
        if(b.landed<500||b.settled<10||b.eroded==0||b.clouds<10||b.back<=0||b.shed<=0||
            b.peak<.004f||cells<700||base<100||wet==0||dust==0||shelter<400)
            throw new AssertionError("weather interaction "+statsVI());
    }
    public void checkHeatVI(boolean lit){
        float k=windVI.oilHeat;
        if(!Float.isFinite(k)||(lit?k<.99f:k>.08f))throw new AssertionError("oil lamp heat "+k);
        System.out.printf("CHECK oil/heat %d %.3f%n",dayV.oil(),k);
    }


private static final boolean CPU_T=false;
    private final long[] timeT=new long[11];
    private long clockT;
    private int clockCountT;
    private long spentT(long start,int slot){
        long now=System.nanoTime();
        timeT[slot]+=now-start;
        return now;
    }
    private void tickT(int step){
        clockT=step==0?System.nanoTime():spentT(clockT,step);
        if(step==7&&++clockCountT==120){
            System.out.printf(java.util.Locale.ROOT,"PROFILE %d us weather %d poses %d sun %d shadows %d rays %d room %d post %d | static %d dynamic %d heroes %d%n",
                tuned?tuneMask:-1,timeT[1]/120000,timeT[2]/120000,timeT[3]/120000,timeT[4]/120000,
                timeT[5]/120000,timeT[6]/120000,timeT[7]/120000,timeT[8]/120000,timeT[9]/120000,timeT[10]/120000);
            clockCountT=0;Arrays.fill(timeT,0);
        }
    }

    private ByteBuffer depthTestT;
    // Opt-in regression check only: full D32 values before any scene colour
    // comparison, including the geometry outside the camera.
    public long depthStampT(int bits){
        int active=glGetInteger(GL_ACTIVE_TEXTURE);
        glActiveTexture(GL_TEXTURE0+8);
        var digest=new java.util.zip.CRC32C();
        try(var state=KnoxPixels.pack()){
            for(int j=0;j<5;j++){
                if((bits&(1<<j))==0)continue;
                int texture=switch(j){case 0->shadowNow;case 1->pointDepth;case 2->sillDepth;case 3->touchDepth;default->zTableVI;};
                if(texture==0)continue;
                state.bind(texture);
                int w=glGetTexLevelParameteri(GL_TEXTURE_2D,0,GL_TEXTURE_WIDTH);
                int h=glGetTexLevelParameteri(GL_TEXTURE_2D,0,GL_TEXTURE_HEIGHT);
                int size=w*h*4;
                if(depthTestT==null||depthTestT.capacity()<size)depthTestT=BufferUtils.createByteBuffer(size);
                depthTestT.clear().limit(size);
                glGetTexImage(GL_TEXTURE_2D,0,GL_DEPTH_COMPONENT,GL_FLOAT,depthTestT);
                digest.update(depthTestT);
            }
            return digest.getValue();
        }finally{
            glActiveTexture(active);
        }
    }

    public void readRadianceT(ByteBuffer image){
        if(builtMS)throw new IllegalStateException("Select native single sample for HDR comparison");
        int active=glGetInteger(GL_ACTIVE_TEXTURE);
        glActiveTexture(GL_TEXTURE0+8);
        try(var state=KnoxPixels.pack()){
            state.bind(hdrColor);
            glGetTexImage(GL_TEXTURE_2D,0,GL_RGBA,GL_HALF_FLOAT,image);
        }finally{
            glActiveTexture(active);
        }
    }


// Winter VI only. Keep the reference program alive, including its uniform
    // locations, so switching does not reset the scene, exposure or camera.
    private Program materialsT,lightT,mistT;
    private boolean earlyT,lightPassT;
    private String depthT(String fs){
        // Camera depth already contains coverage-tested, opaque geometry.
        // Leave depth writes off in the colour pass. A discarded pixel never
        // changes visibility, even on implementations that test before shading.
        return patchIV(fs,"#version 330 core","#version 330 core\n#extension GL_ARB_shader_image_load_store : require\nlayout(early_fragment_tests) in;");
    }
    private static final int PLANKS_T=1,PLAIN_T=2,MIXED_T=4;
    private final Program[] bySurfaceT=new Program[5];
    private boolean drawingT,surfacesT;
    private static void exchangeT(Program a,Program b){
        int id=a.id;a.id=b.id;b.id=id;
        var u=a.uniforms;a.uniforms=b.uniforms;b.uniforms=u;
    }
    private void beginVariantsT(){
        if(!tuned||lighting!=FULL_VI||featuresIV!=1023)return;
        drawingT=tune(MATERIALS);
        surfacesT=tune(SURFACE);
        lightPassT=lightT!=null&&tune(STATIONARY);
        if(lightPassT)exchangeT(relightVI,lightT);
        if(drawingT)exchangeT(roomIV,materialsT);
    }
    private void endVariantsT(){
        if(drawingT)exchangeT(roomIV,materialsT);
        if(lightPassT)exchangeT(relightVI,lightT);
        drawingT=surfacesT=lightPassT=false;
    }
    private void freeVariantsT(){
        endVariantsT();
        if(lightT!=null){glDeleteProgram(lightT.id);lightT=null;}
        if(mistT!=null){glDeleteProgram(mistT.id);mistT=null;}
        if(materialsT!=null){glDeleteProgram(materialsT.id);materialsT=null;}
        for(int i=1;i<bySurfaceT.length;i++)if(bySurfaceT[i]!=null){
            glDeleteProgram(bySurfaceT[i].id);bySurfaceT[i]=null;
        }
    }
    private Program materialT(String fs,String name){
        Program p=installIV(name,"drift6.vert",fs);
        bindClock(p);
        return p;
    }
    private void installVariantsT(String fs){
        earlyT=GL.getCapabilities().GL_ARB_shader_image_load_store;
        if(earlyT&&hasRetainedVI){
            String shade=shaderText.get("relight6.frag");
            lightT=materialT(depthT(shade),"relight-t");
        }
        // Keep the same runtime sin/cos for the penumbra. Folding the angle
        // changes FP16 rounding and can show up in the temporal reconstruction.
        fs=patchIV(fs,"turn(enabled(2097152)?","turn((uMode&2097152)!=0?");
        fs=patchIV(fs,"return (uMode&bit)!=0;","return ("+FULL_VI+"&bit)!=0;");
        fs=patchIV(fs,"return (uPlan&flag)!=0;","return (1023&flag)!=0;");
        fs=stringOnlyT(fs);
        materialsT=materialT(fs,"room-tuned");
        // Static, interior only. These ranges contain no refractor, hanging
        // lights, wind-borne objects or overhead fittings. Keep the outside
        // and moving meshes on their original material inputs.
        String base=patchIV(fs,"if(uService5){","if(false){");
        base=patchIV(base,"if(vFinish>=40){","if(false){");
        base=patchIV(base,"if(vFinish>=30&&vFinish<=34){","if(false){");
        base=patchIV(base,"if(m>=20&&m<=29){","if(false){");
        base=patchIV(base,"if (uYard)","if (false)");
        if(earlyT)base=depthT(base);
        // Neighbouring lanes still supply the surface derivatives. Skip
        // only the explicit-LOD shadow work whose result cannot be written.
        if(earlyT&&GL.getCapabilities().OpenGL45){
            base=patchIV(base,"#version 330 core","#version 450 core");
            base=patchIV(base,"if(stop>1){","if(stop>1&&!gl_HelperInvocation){");
            base=patchIV(base,"if(enabled(SKYMAP)){","if(!gl_HelperInvocation&&enabled(SKYMAP)){");
            base=patchIV(base,"if(cosL>.0){","if(!gl_HelperInvocation&&cosL>.0){");
        }
        bySurfaceT[PLANKS_T]=materialT(localT(base,"1"),"timber-t");
        // The game draws skinned actors, not the offline stand-in capsules.
        if(actorMotion==null)bySurfaceT[PLAIN_T]=materialT(localT(base,"0"),"paint-t");
        bySurfaceT[MIXED_T]=materialT(base,"fixtures-t");
    }
    // 21 Dec 2026, author. On this set the old hurricane lamp is gone.
    // Keep slot zero for the common atlas layout. Fold its zero radiance
    // out of the paint and glass and use a uniform bound for the remaining
    // bulbs. A missed depth/normal test must still get all 24 real lights.
    private static String stringOnlyT(String fs){
        fs=patchIV(fs,"uniform float uFestoon,uFire;","uniform float uFestoon; const float uFire=0.;");
        fs=fs.replace("uTint[0]","vec3(0.)");
        fs=patchIV(fs,"bool chimney=(dot(lamp,lamp)<.012&&vFinish==9);","bool chimney=false;");
        int a=fs.indexOf("        vec3 edgeColour=materials?");
        int b=fs.indexOf("    }\n    if(enabled(THIN)){",a);
        if(a<0||b<a)throw new IllegalStateException("VI bulb loop");
        String loop=fs.substring(a,b);
        loop=spanV(loop,"if(i==0){","light+=incident*nl;","");
        loop=spanV(loop,"if(i==0&&finish.glass>.5){","if(i>0){","");
        loop=patchIV(loop,"if(i>0){","{");
        loop=patchIV(loop,"for(int i=start;i<stop;i++){","for(int i=1;i<uCount;i++){");
        loop=patchIV(loop,"(chimney&&i==0)||","");
        loop=patchIV(loop,"if(i>0&&vFinish==14","if(vFinish==14");
        return fs.substring(0,a)+"        if(stop>1){\n"+loop+"        }\n"+fs.substring(b);
    }

    private static String localT(String fs,String surface){
        // Only a homogeneous, still batch gets this substitution. A moving
        // page, bottle or toy always keeps the original per-vertex material.
        String input="flat in int vFinish;";
        int i=fs.indexOf(input);
        if(i<0)throw new IllegalStateException("VI material layout");
        i+=input.length();
        return fs.substring(0,i)+fs.substring(i).replace("vFinish",surface);
    }
    private static int surfaceT(Part p){
        if(p.moves!=STILL||p.finish==null||p.glass||p.outside||p.indexCount==0)return 0;
        int first=p.finish[p.indices[0]];
        boolean same=true;
        for(int i=0;i<p.indexCount;i++){
            int material=p.finish[p.indices[i]]&255;
            if(material==8||material>=20)return 0;
            if(first!=material)same=false;
        }
        if(same&&(first==1||first==0))return first==1?PLANKS_T:PLAIN_T;
        return MIXED_T;
    }
    private void bindSurfacesT(float time,float gust,boolean best){
        int need=earlyT?(MIXED_T|(standInsShown?PLAIN_T:0)):0;
        for(int i=0;i<still.size();i++){
            Part part=still.get(i);
            if(!haveListsT||part.batchesT==null||part.batchesT.submitted!=0)need|=part.surfaceT;
        }
        for(int i=1;i<bySurfaceT.length;i*=2){
            Program p=bySurfaceT[i];
            if(p==null||(need&i)==0)continue; // only visible groups
            exchangeT(roomIV,p);
            bindRoomT(time,gust,best);
            uniform(roomIV.u("uModel"),identity);
            uniform3(roomIV.u("uNormalMat"),identity3);
            glUniform1i(roomIV.u("uYard"),0);
            exchangeT(roomIV,p);
        }
    }
    private void mistProgramT(String fs){
        // Do not sample the wind field and noise where the same mass and
        // radius checks would discard them anyway.
        fs=patchIV(fs,"float powder6(vec3 m,vec3 flow){","float powder6(vec3 m){");
        fs=patchIV(fs,"powder6(metres,drift(metres,uGust))","powder6(metres)");
        fs=patchIV(fs,"if(mass<.002)return 0.;","if(mass<.002)return 0.; vec3 flow=drift(m,uGust);");
        fs=patchIV(fs,"float patchy=.69+.47*noise(","if(any(notEqual(tint,vec3(0.)))){float patchy=.69+.47*noise(");
        fs=patchIV(fs,"trans*patchy;","trans*patchy;}");
        fs=patchIV(fs,"float lit6=step(","if(powder!=0.){float lit6=step(");
        fs=patchIV(fs,"trans*=exp(-powder*stride*.44);","trans*=exp(-powder*stride*.44);}");
        // 21 Dec 2026, author. Only sockets 1..24 enter the fog now.
        // Their cube faces are all 192 px. Keep the original axis ties.
        fs=patchIV(fs,"if(uCount>0&&metres.z>2.05)other+=.026*warmMist(metres,0,dir,3.8);","");
        fs=patchIV(fs,"uniform int uCount;","uniform int uCount; uniform float warmReachT;");
        fs=patchIV(fs,"if(uCount>1 && metres.z< -3.8){","if(uCount>1 && metres.z< warmReachT){");
        fs=patchIV(fs,"float near=i==0?.022:.046;","float near=.046;");
        fs=spanV(fs,"    vec3 a=abs(r);","    vec2 uv=lo+cell*",
            "    vec3 a=abs(r);\n"+
            "    bool side=a.x>=max(a.y,a.z),top=a.y>=a.z;\n"+
            "    int f=side?int(r.x<0.):top?2+int(r.y<0.):4+int(r.z<0.);\n"+
            "    vec3 dir=side?vec3(r.zy,a.x):top?vec3(r.xz,a.y):vec3(r.xy,a.z);\n"+
            "    uint slot=uint(i-1); cell=192.;\n"+
            "    lo=vec2(192.*float(6u*(slot%3u)+uint(f)),512.+192.*float(slot/3u));\n");
        mistT=installIV("squall-t",airIV.vert,fs);
        bindClock(mistT);
    }


// The resolved depth is only distinct for MSAA. A second colour-only
    // framebuffer view lets tone read depth without attaching the sampled image.
    private boolean sharedT;
    private int toneTargetT,idleFocusT;
    private void pickTargetsT(boolean share){
        if(depthTex!=0&&sharedT==share)return;
        if(depthFbo!=0){glDeleteFramebuffers(depthFbo);depthFbo=0;}
        if(!sharedT&&depthTex!=0)glDeleteTextures(depthTex);
        if(toneTargetT!=0){glDeleteFramebuffers(toneTargetT);toneTargetT=0;}
        sharedT=share;
        if(share){
            depthTex=hdrDepth;
            toneTargetT=colorFbo(pictureTex);
        }else{
            depthTex=target(GL_DEPTH_COMPONENT32F,width,height,GL_DEPTH_COMPONENT,GL_FLOAT,GL_NEAREST);
            depthFbo=depthOnlyFbo(depthTex);
        }
        glBindFramebuffer(GL_FRAMEBUFFER,pictureFbo);
        glFramebufferTexture2D(GL_FRAMEBUFFER,GL_DEPTH_ATTACHMENT,GL_TEXTURE_2D,depthTex,0);
        check("picture");
    }
    private void prepareTargetsT(){
        boolean compact=tune(TARGETS);
        if(sharedT!=(compact&&!builtMS)||(!compact&&dofTex==0)){
            int active=glGetInteger(GL_ACTIVE_TEXTURE);
            glActiveTexture(GL_TEXTURE0+13);
            pickTargetsT(compact&&!builtMS);
            if(!compact&&dofTex==0)allocateFocusT();
            glBindTexture(GL_TEXTURE_2D,0);
            glActiveTexture(active);
        }
    }
    private void allocateFocusT(){
        dofTex=target(GL_RGBA16F,width,height,GL_RGBA,GL_FLOAT,GL_LINEAR);
        dofFbo=colorFbo(dofTex);
        idleFocusT=0;
    }
    private void clearTargetsT(){
        if(sharedT)depthTex=0; // hdrDepth owns this allocation.
        if(toneTargetT!=0)glDeleteFramebuffers(toneTargetT);
        toneTargetT=idleFocusT=0;sharedT=false;
    }


// Projection of a conservative box. Corner extrema suffice on the positive
    // side of the eye plane. For a crossing box, use the whole viewport unless
    // one and the same clipping plane rules all eight corners out.
    private static final class BoxT {
        float x,y,z,X,Y,Z;
        BoxT(){clear();}
        void clear(){x=y=z=Float.POSITIVE_INFINITY;X=Y=Z=Float.NEGATIVE_INFINITY;}
        void add(float a,float b,float c){
            x=Math.min(x,a);y=Math.min(y,b);z=Math.min(z,c);
            X=Math.max(X,a);Y=Math.max(Y,b);Z=Math.max(Z,c);
        }
        void vertex(Part p,int k,boolean drift){
            int a=k*STRIDE;
            float b=p.data[a],c=p.data[a+1],d=p.data[a+2];
            add(b,c,d);
            if(drift&&p.finish!=null&&p.finish[k]==10&&d< -5.31f*U&&c<.66f*U&&d> -8.01f*U)
                Y=Math.max(Y,c+.201f*U);
            if(p.outside)z=Math.min(z,d-.004f*U);
        }
        void bounds(float a,float b,float c,float r){x=a-r;y=b-r;z=c-r;X=a+r;Y=b+r;Z=c+r;}
        void grow(float d){x-=d;y-=d;z-=d;X+=d;Y+=d;Z+=d;}
        boolean sees(Matrix4f m){return m.testAab(x,y,z,X,Y,Z);}
    }
    private static final class RectT {
        int x,y,X,Y;
        void clear(){x=y=Integer.MAX_VALUE;X=Y=0;}
        void set(int l,int b,int r,int t){x=l;y=b;X=r;Y=t;}
        void include(int l,int b,int r,int t){
            if(l>=r||b>=t)return;
            x=Math.min(x,l);y=Math.min(y,b);X=Math.max(X,r);Y=Math.max(Y,t);
        }
        void include(RectT a){include(a.x,a.y,a.X,a.Y);}
        boolean empty(){return x>=X||y>=Y;}
        long area(){return empty()?0:(X-x)*(long)(Y-y);}
        void append(Matrix4f m,BoxT a,int w,int h,int padX,int padY){
            if(a.x>a.X)return;
            float l=Float.POSITIVE_INFINITY,b=l,r=-l,t=-l;
            boolean behind=false;
            for(int i=0;i<8;i++){
                float u=(i&1)==0?a.x:a.X,v=(i&2)==0?a.y:a.Y,q=(i&4)==0?a.z:a.Z;
                float W=m.m03()*u+m.m13()*v+m.m23()*q+m.m33();
                if(W<=.001f){behind=true;break;}
                float U=(m.m00()*u+m.m10()*v+m.m20()*q+m.m30())/W;
                float V=(m.m01()*u+m.m11()*v+m.m21()*q+m.m31())/W;
                l=Math.min(l,U);r=Math.max(r,U);b=Math.min(b,V);t=Math.max(t,V);
            }
            if(behind){
                if(a.sees(m))include(0,0,w,h);
                return;
            }
            include(Math.max(0,(int)Math.floor((l*.5f+.5f)*w)-padX),Math.max(0,(int)Math.floor((b*.5f+.5f)*h)-padY),
                    Math.min(w,(int)Math.ceil((r*.5f+.5f)*w)+padX),Math.min(h,(int)Math.ceil((t*.5f+.5f)*h)+padY));
        }
        void copy(int bit){if(!empty())glBlitFramebuffer(x,y,X,Y,x,y,X,Y,bit,GL_NEAREST);}
    }
    private static final boolean COUNTS_T=false;
    private int countFrameT;
    private final RectT wireBoundsT=new RectT(),shelfBoundsT=new RectT(),unionT=new RectT();
    private final BoxT lampBoxT=new BoxT();
    private final BoxT[] shelfGlassT=new BoxT[32];
    private final float[] bulbsT=new float[90];
    private void indexGlassT(Part p,int i){
        // Bins only affect coverage bounds. The index order stays unchanged.
        int slot=Math.max(0,Math.min(31,(int)((p.data[p.indices[i]*STRIDE]+6*U)*32/(12*U))));
        BoxT a=shelfGlassT[slot];
        if(a==null)a=shelfGlassT[slot]=new BoxT();
        for(int j=0;j<3;j++)a.vertex(p,p.indices[i+j],false);
    }
    private boolean glassT(){
        wireBoundsT.clear();shelfBoundsT.clear();
        // The shader limits shelf refraction to eight pixels in each
        // direction. Include the linear footprint and raster edge.
        for(BoxT a:shelfGlassT)if(a!=null&&a.sees(viewProj))
            shelfBoundsT.append(viewProj,a,width,height,58,58);
        // Both dead and lit bulbs. 26 cm to the background, 7.8 cm inside
        // the glass plus both interfaces, profile, swing and tail deformation.
        // UV blending lies between the projected endpoints.
        for(int i=0;i<bulbsT.length;i+=3){
            lampBoxT.bounds(bulbsT[i],bulbsT[i+1],bulbsT[i+2],.59f*U);
            if(lampBoxT.sees(viewProj))wireBoundsT.append(viewProj,lampBoxT,width,height,4,4);
        }
        unionT.clear();unionT.include(shelfBoundsT);unionT.include(wireBoundsT);
        long total=wireBoundsT.area()+shelfBoundsT.area();
        if(unionT.area()<=total+(long)width*height/22){
            unionT.copy(GL_COLOR_BUFFER_BIT);total=unionT.area();
        }else{
            shelfBoundsT.copy(GL_COLOR_BUFFER_BIT);wireBoundsT.copy(GL_COLOR_BUFFER_BIT);
        }
        if(COUNTS_T&&countFrameT%120==0)System.out.printf("TUNE glass pixels=%d/%d shelf=%d%n",total,width*height,shelfBoundsT.area());
        return !shelfBoundsT.empty();
    }


// Preserve the original primitive order. One visibility list is shared
    // by the camera Z, material and incident-light passes. All limits are
    // conservative for subpixel jitter, accumulation and moving parts.
    private final org.joml.FrustumIntersection frustumT=new org.joml.FrustumIntersection();
    private final Matrix4f coarseT=new Matrix4f(),lastCameraT=new Matrix4f();
    private final Vector3f lowT=new Vector3f(),highT=new Vector3f();
    private boolean cachedViewT,haveListsT;
    private static final int GROUP_T=96*3;
    private final BoxT crestT=new BoxT();
    private final RectT crestPixelsT=new RectT();
    private static final class BatchesT {
        final BoxT[] boxes;
        final org.lwjgl.PointerBuffer starts;
        final IntBuffer lengths;
        final int count;
        int submitted;
        BatchesT(Part p,BoxT crest){
            count=p.indexCount-p.serviceCount;
            boxes=new BoxT[(count+GROUP_T-1)/GROUP_T];
            lengths=BufferUtils.createIntBuffer(boxes.length);
            starts=BufferUtils.createPointerBuffer(boxes.length);
            int next=0;
            for(int j=0;j<p.indexCount;j+=3){
                int first=p.indices[j];
                if(p.serviceCount!=0&&(p.finish[first]==5&&(p.data[first*STRIDE+2]>2*U||(p.tumblers!=null&&p.tumblers.get(first)))))continue;
                int id=next/GROUP_T;
                if(boxes[id]==null)boxes[id]=new BoxT();
                boolean canRise=false;
                for(int k=j;k<j+3;k++){
                    int v=p.indices[k];
                    boxes[id].vertex(p,v,true);
                    if(p.finish!=null&&p.finish[v]==10&&p.data[v*STRIDE+2]<-5.31f*U&&p.data[v*STRIDE+1]<.66f*U)
                        canRise=true;
                }
                if(canRise&&!p.glass&&!p.outside)
                    for(int k=j;k<j+3;k++)crest.vertex(p,p.indices[k],true);
                next+=3;
            }
            if(next!=count)throw new IllegalStateException("VI service range");
            for(BoxT a:boxes)a.grow(.003f);
        }
        void filter(org.joml.FrustumIntersection plane){
            lengths.clear();starts.clear();submitted=0;
            int lo=-1;
            for(int i=0;i<=boxes.length;i++){
                BoxT a=i==boxes.length?null:boxes[i];
                if(a!=null&&plane.testAab(a.x,a.y,a.z,a.X,a.Y,a.Z)){
                    if(lo<0)lo=i*GROUP_T;
                }else if(lo>=0){
                    int len=Math.min(count,i*GROUP_T)-lo;
                    starts.put(4L*lo);lengths.put(len);
                    submitted+=len;lo=-1;
                }
            }
            starts.flip();lengths.flip();
        }
        void draw(){
            int n=lengths.remaining();
            if(n==1)glDrawElements(GL_TRIANGLES,lengths.get(0),GL_UNSIGNED_INT,starts.get(0));
            else if(n>1)glMultiDrawElements(GL_TRIANGLES,lengths,GL_UNSIGNED_INT,starts);
        }
    }
    private void indexT(Part p){
        if(p.indexCount==0||p.size==0||p.texture==null)return;
        if(p.moves==STILL){
            p.batchesT=new BatchesT(p,crestT);
            return;
        }
        if(p.moves==WindModel.MOVE||p.moves==GARLAND||p.moves==SWAG||p.moves>=PLUSH)return;
        p.localT=new BoxT();p.worldT=new BoxT();
        for(int i=0;i<p.size;i+=STRIDE)p.localT.add(p.data[i],p.data[i+1],p.data[i+2]);
        p.localT.grow(.003f);
    }
    private void refreshBoxT(Part p){
        BoxT a=p.localT,b=p.worldT;
        float e=p.moves==PAGE?2*p.length+.004f:p.moves==PAPER||p.moves==PINNED?Math.abs(p.lift):0;
        p.now.transformAab(a.x-e,a.y-e,a.z-e,a.X+e,a.Y+e,a.Z+e,lowT,highT);
        b.clear();b.add(lowT.x,lowT.y,lowT.z);b.add(highT.x,highT.y,highT.z);
        b.grow(.003f);
    }
    private void visibilityT(){
        haveListsT=tune(VISIBILITY);
        if(!haveListsT){cachedViewT=false;return;}
        // Pad the entire jitter envelope, including the fixed-centre bulb
        // samples and edge pixels of MSAA. The real projection never changes.
        boolean atRest=tune(STATIONARY)&&!walking&&grip==null;
        coarseT.set(proj).m20(0).m21(0)
            .m00(proj.m00()/(1+8f/Math.max(1,width)))
            .m11(proj.m11()/(1+8f/Math.max(1,height))).mul(view);
        if(Math.abs(proj.m20())*width>6||Math.abs(proj.m21())*height>6){
            haveListsT=cachedViewT=false;return;
        }
        if(!atRest||!cachedViewT||!coarseT.equals(lastCameraT)){
            frustumT.set(coarseT,false);
            int total=0,used=0;
            for(int i=0;i<still.size();i++){
                BatchesT a=still.get(i).batchesT;
                if(a!=null){a.filter(frustumT);total+=a.count;used+=a.submitted;}
            }
            if(COUNTS_T&&(atRest||countFrameT%120==0))
                System.out.printf("TUNE geometry atRest=%b tris=%d/%d%n",atRest,used/3,total/3);
            lastCameraT.set(coarseT);
            cachedViewT=atRest;
        }
        for(int i=0;i<moving.size();i++){
            Part p=moving.get(i);
            if(p.localT==null)continue;
            refreshBoxT(p);
            BoxT a=p.worldT;
            p.onScreenT=frustumT.testAab(a.x,a.y,a.z,a.X,a.Y,a.Z);
        }
    }
    private void drawListT(Part p){
        if(p.serviceCount!=0)glBindBuffer(GL_ELEMENT_ARRAY_BUFFER,p.serviceIndex);
        p.batchesT.draw();
        if(p.serviceCount!=0)glBindBuffer(GL_ELEMENT_ARRAY_BUFFER,p.ibo);
    }


// The projected sun depth is static geometry plus moving casters. Restore
    // only the previous footprints before adding the current poses. Restoring
    // a slightly larger region is exact: the pass draws all current casters,
    // including the ones that overlap. New sun/size/renderer gets a full copy.
    private final RectT[] damageT={new RectT(),new RectT(),new RectT(),new RectT(),new RectT()};
    private final RectT areaT=new RectT();
    private final BoxT poseT=new BoxT(),cordMainT=new BoxT(),cordEndT=new BoxT(),bridgeT=new BoxT();
    private int damageCountT;
    private boolean shadowReadyT;
    private static long joinAreaT(RectT a,RectT b){
        return (long)(Math.max(a.X,b.X)-Math.min(a.x,b.x))*(Math.max(a.Y,b.Y)-Math.min(a.y,b.y));
    }
    private void changedT(BoxT b){
        if(!b.sees(lightMatrix))return;
        areaT.clear();areaT.append(lightMatrix,b,shadowW,shadowH,5,5);
        if(areaT.empty())return;
        long cost=Long.MAX_VALUE;
        int target=0;
        for(int i=0;i<damageCountT;i++){
            RectT q=damageT[i];
            long extra=joinAreaT(q,areaT)-q.area();
            if(extra<cost){target=i;cost=extra;}
        }
        if(cost>areaT.area()+shadowW*shadowH/48&&damageCountT<damageT.length){
            target=damageCountT++;
            damageT[target].clear();
        }
        damageT[target].include(areaT);
    }
    private void cordExtentT(Part p){
        for(int i=0;i<p.indexCount;i+=3){
            int tail=0;
            for(int j=0;j<3;j++){
                int k=p.indices[i+j]*STRIDE;
                float x=p.data[k],y=p.data[k+1];
                if(x>2.2f||x>2.165f&&y<2.92f)tail++;
            }
            BoxT b=tail==0?cordMainT:tail==3?cordEndT:bridgeT;
            for(int j=0;j<3;j++)b.vertex(p,p.indices[i+j],false);
        }
    }
    private void cordShadowT(Part p,BoxT b,boolean tail){
        if(b.x>b.X)return;
        float turn=0,shift=0;
        if(tail)turn=Math.abs(tailOut);
        if(!tail||b==bridgeT)for(int i=0;i<4;i++){
            turn=Math.max(turn,Math.abs(swag[i]));
            shift=Math.max(shift,Math.abs(swagSide[i]));
        }
        // |sin(a)| <= |a| and 1-cos(a) <= a*a/2, in the same model frame
        // as shadow.vert. Include triangles straddling a cable support.
        float y=Math.max(Math.abs(b.y-2.95f),Math.abs(b.Y-2.95f));
        float z=Math.max(Math.abs(b.z),Math.abs(b.Z));
        float dy=y*turn*turn*.5f+z*turn,dz=y*turn+z*turn*turn*.5f;
        if(tail){
            float s=Math.abs(tailSide),x=Math.max(Math.abs(b.x-2.2f),Math.abs(b.X-2.2f));
            shift+=(y+dy)*s+x*s*s*.5f;
            dy+=x*s+(y+dy)*s*s*.5f;
        }
        p.now.transformAab(b.x-shift,b.y-dy,b.z-dz,b.X+shift,b.Y+dy,b.Z+dz,lowT,highT);
        poseT.clear();poseT.add(lowT.x,lowT.y,lowT.z);poseT.add(highT.x,highT.y,highT.z);
        poseT.grow(.003f);changedT(poseT);
    }
    private void collectDamageT(){
        damageCountT=0;
        for(int i=0;i<moving.size();i++){
            Part p=moving.get(i);
            if(p.hidden||p.glass||(p.moves==PAGE&&p.pageFrom<0f)||(p.moves==PENCIL&&pencilGone)||(p.moves==BOTTLE&&bottleGone))continue;
            if(p.localT!=null){
                if(!haveListsT)refreshBoxT(p);
                changedT(p.worldT);
            }else if(p==cordV.mesh){
                cordShadowT(p,cordMainT,false);cordShadowT(p,cordEndT,true);cordShadowT(p,bridgeT,true);
            }else if(p.moves==WindModel.MOVE){
                // Use each complete deformed object. A triangle can span several
                // rows of a sheet or the seam between a bag and its handles.
                FloatBuffer data=debrisVI.upload;
                for(int k=0;k<looseVI.count;k++){
                    if(!looseVI.pieces[k].present)continue;
                    poseT.clear();
                    int stop=debrisVI.first[k+1]*STRIDE;
                    for(int v=debrisVI.first[k]*STRIDE;v<stop;v+=STRIDE)
                        poseT.add(data.get(v),data.get(v+1),data.get(v+2));
                    poseT.grow(.002f);changedT(poseT);
                }
            }else if(p.moves==PLUSH&&grip==null){
                p.now.transformPosition(p.bounds,objectCenter);
                poseT.bounds(objectCenter.x,objectCenter.y,objectCenter.z,p.extent+.03f);changedT(poseT);
            }else{
                shadowReadyT=false;return;
            }
        }
        for(int i=0;i<HEROES;i++){
            int b=i*CAPSULES*CAPSULE;
            for(int j=0;j<heroCount[i];j++,b+=CAPSULE){
                poseT.clear();
                poseT.add(heroCaps[b],heroCaps[b+1],heroCaps[b+2]);poseT.add(heroCaps[b+3],heroCaps[b+4],heroCaps[b+5]);
                poseT.grow(heroCaps[b+6]+.002f);
                changedT(poseT);
            }
        }
        // Fold touching footprints if it costs less than another transfer.
        for(int i=0;i<damageCountT;i++){
            RectT a=damageT[i];
            for(int j=i+1;j<damageCountT;){
                RectT b=damageT[j];
                if(joinAreaT(a,b)<=a.area()+b.area()+shadowW*shadowH/38){
                    a.include(b);
                    damageT[j]=damageT[--damageCountT];damageT[damageCountT]=b;
                }else j++;
            }
        }
        shadowReadyT=true;
    }
    private void restoreShadowT(){
        long pixels=0;
        boolean active=tune(SHADOWS);
        if(active&&shadowReadyT)for(int j=0;j<damageCountT;j++)pixels+=damageT[j].area();
        if(active&&shadowReadyT&&pixels<(long)shadowW*shadowH*.85){
            for(int j=0;j<damageCountT;j++)damageT[j].copy(GL_DEPTH_BUFFER_BIT);
        }else{
            glBlitFramebuffer(0,0,shadowW,shadowH,0,0,shadowW,shadowH,GL_DEPTH_BUFFER_BIT,GL_NEAREST);
            pixels=(long)shadowW*shadowH;
        }
        if(COUNTS_T&&active&&countFrameT%120==0)System.out.printf("TUNE sun pixels=%d/%d rects=%d%n",pixels,shadowW*shadowH,damageCountT);
        shadowReadyT=false;
        if(active)collectDamageT();
    }


// The four object-space maps share a fixed triangle tree for the room.
    // Store only its nearest hit (record index + original FP32 distance).
    // Always intersect moving meshes and people, apply current light, shade
    // and generate roughness levels on the original schedule.
    private Program recordHitT,replayHitT;
    private final float[] hitOriginT=new float[12];
    private int hitMapT,hitFboT,validHitT,reusedHitT,tracedHitT;
    private void installHitsT(){
        String s=shaderText.get("cycle-"+probeIV.frag);
        int end=s.indexOf("    bool bvh=",s.indexOf("void main()"));
        if(end<0)throw new IllegalStateException("VI reflection tree");
        String pre=s.substring(0,end);
        pre=patchIV(pre,"void intersectRoom(","int resultT=-1;\nvoid intersectRoom(");
        pre=patchIV(pre,"dist=z;touched=true;","dist=z;touched=true;resultT=at;");
        // If the original traversal used up its safety bound, near dynamic hits
        // could prune a different subtree. Run the exact traversal in that case.
        pre=patchIV(pre,"if(touched)normal=", "if(at<stop)resultT=-2;\n    if(touched)normal=");
        pre+="    intersectRoom(p,d,0,dist,pigment,n);\n    fragColor=vec4(float(resultT),dist,0.,0.);\n}\n";
        recordHitT=installIV("settled-hit",probeIV.vert,pre);
        s=patchIV(s,"uniform int uLayer;", "uniform int uLayer;\nuniform sampler2D uFixedHitT;");
        s=patchIV(s,"            intersectRoom(p,d,i,dist,pigment,n);",
            "            if(i==0){\n"+
            "                vec2 hit=texelFetch(uFixedHitT,ivec2(gl_FragCoord.xy),0).xy;\n"+
            "                if(hit.x>=-1.){\n"+
            "                    if(hit.x>=0.&&hit.y<dist){\n"+
            "                        int at=int(hit.x);vec4 a=recordAt(at),b=recordAt(at+1),c=recordAt(at+2);\n"+
            "                        dist=hit.y;pigment=vec3(a.w,b.w,c.w);\n"+
            "                        n=normalize(transpose(mat3(uInvObject[0]))*cross(b.xyz,c.xyz));\n"+
            "                    }\n"+
            "                    continue;\n"+
            "                }\n"+
            "            }\n"+
            "            intersectRoom(p,d,i,dist,pigment,n);");
        replayHitT=installIV("live-hit",probeIV.vert,s);
        for(Program p:new Program[]{recordHitT,replayHitT}){
            bindClock(p);
        }
    }
    private void prepareHitsT(int update){
        int draw=0;
        for(int i=0;i<4;i++)if((update&(1<<i))!=0){
            int at=3*i;
            boolean found=(validHitT&(1<<i))!=0;
            for(int j=at;j<at+3;j++){
                float value=originsIV.get(j);
                if(value!=hitOriginT[j])found=false;
                hitOriginT[j]=value;
            }
            if(!found)draw|=1<<i;
        }
        if(COUNTS_T){
            int work=Integer.bitCount(draw);
            tracedHitT+=work;reusedHitT+=Integer.bitCount(update)-work;
            if(tracedHitT+reusedHitT>=100){
                System.out.printf("TUNE mirror stationary reused=%d new=%d%n",reusedHitT,tracedHitT);
                tracedHitT=reusedHitT=0;
            }
        }
        if(draw==0)return;
        if(hitMapT==0){
            glActiveTexture(GL_TEXTURE0+11);
            hitMapT=target(GL_RG32F,6*FACE_R,4*FACE_R,GL_RG,GL_FLOAT,GL_NEAREST);
            hitFboT=colorFbo(hitMapT);
        }else glBindFramebuffer(GL_FRAMEBUFFER,hitFboT);
        Program p=recordHitT;
        glUseProgram(p.id);feed(p,13,nodesIII,"uTree");
        glUniform3fv(p.u("uOrigins"),originsIV);
        uniform(p.u("uInvObject"),identity);
        for(int j=0;j<4;j++)if((draw&(1<<j))!=0){
            glViewport(0,FACE_R*j,6*FACE_R,FACE_R);glUniform1i(p.u("uLayer"),j);
            glDrawArrays(GL_TRIANGLES,0,3);
        }
        validHitT|=draw;
    }
    private void releaseHitsT(){
        if(hitFboT!=0)glDeleteFramebuffers(hitFboT);
        if(hitMapT!=0)glDeleteTextures(hitMapT);
        validHitT=hitFboT=hitMapT=0;
        if(recordHitT!=null){glDeleteProgram(recordHitT.id);recordHitT=null;}
        if(replayHitT!=null){glDeleteProgram(replayHitT.id);replayHitT=null;}
    }


// Submit repeated shadow work once per pose. The camera, contact and
    // cubemap projections keep their own tests. The same matrices feed the
    // same cylinder and sphere meshes, now instanced instead of drawn singly.
    private static final class JointT {
        final Matrix4f shaft=new Matrix4f(),a=new Matrix4f(),b=new Matrix4f();
        boolean longEnough;
        float x,y,z,r;
    }
    private final JointT[] bodiesT=new JointT[HEROES*CAPSULES];
    private int actorCountT;
    private static final int STEP_T=48;
    private final FloatBuffer shaftsT=BufferUtils.createFloatBuffer(16*HEROES*CAPSULES);
    private final FloatBuffer spheresT=BufferUtils.createFloatBuffer(32*HEROES*CAPSULES);
    private final Part[][] facesT=new Part[6*LAMPS][];
    private Program actorsT;
    private void prepareActorsT(){
        for(int i=0;i<bodiesT.length;i++)bodiesT[i]=new JointT();
        shaderText.put("casts-t.vert","#version 330 core\nlayout(location=0) in vec3 aPos;\n"+
            "uniform mat4 uLightViewProj; uniform mat4 uModel["+STEP_T+"];\n"+
            "void main(){gl_Position=uLightViewProj*uModel[gl_InstanceID]*vec4(aPos,1.);}\n");
        shaderText.put("casts-t.frag","#version 330 core\nvoid main(){}\n");
        actorsT=program("casts-t.vert","casts-t.frag");
    }
    private void prepareFacesT(){
        for(int j=0;j<still.size();j++){
            Part p=still.get(j);
            if(p.indexV==0||p.outside||p.glass)continue;
            p.faceVaoT=glGenVertexArrays();
            glBindVertexArray(p.faceVaoT);
            glBindBuffer(GL_ARRAY_BUFFER,p.vbo);
            glEnableVertexAttribArray(0);glVertexAttribPointer(0,3,GL_FLOAT,false,STRIDE*4,0);
            glEnableVertexAttribArray(2);glVertexAttribPointer(2,2,GL_FLOAT,false,STRIDE*4,24);
            glBindBuffer(GL_ELEMENT_ARRAY_BUFFER,p.indexV);
        }
        glBindVertexArray(0);
        Part[] list=new Part[still.size()];
        for(int slot=0;slot<facesT.length;slot++){
            int n=0;
            for(int j=0;j<still.size();j++){
                Part p=still.get(j);
                if(p.faceVaoT!=0&&p.limitV[slot]!=p.limitV[slot+1])list[n++]=p;
            }
            facesT[slot]=Arrays.copyOf(list,n);
        }
    }
    private void freeActorsT(){
        if(actorsT!=null){glDeleteProgram(actorsT.id);actorsT=null;}
        for(int j=0;j<still.size();j++){
            Part p=still.get(j);
            if(p.faceVaoT!=0){glDeleteVertexArrays(p.faceVaoT);p.faceVaoT=0;}
        }
    }
    private void frameSubmissionT(){
        actorCountT=0;
        for(int h=0;h<HEROES;h++){
            int c=h*CAPSULES*CAPSULE;
            for(int j=0;j<heroCount[h];j++,c+=CAPSULE){
                JointT pose=bodiesT[actorCountT++];
                capA.set(heroCaps[c],heroCaps[c+1],heroCaps[c+2]);
                capB.set(heroCaps[c+3],heroCaps[c+4],heroCaps[c+5]);
                float r=heroCaps[c+6];
                pose.x=(capA.x+capB.x)*.5f;pose.y=(capA.y+capB.y)*.5f;pose.z=(capA.z+capB.z)*.5f;
                capB.sub(capA,capD);
                pose.r=r+Math.max(Math.abs(capD.x),Math.max(Math.abs(capD.y),Math.abs(capD.z)))*.5f;
                float length=capD.length();
                pose.longEnough=length>1e-4f;
                if(pose.longEnough){
                    capTurn.rotationTo(0,1,0,capD.x/length,capD.y/length,capD.z/length);
                    pose.shaft.translation(capA).rotate(capTurn).scale(r,length,r);
                }
                pose.a.translation(capA).scale(r);
                pose.b.translation(capB).scale(r);
            }
        }
        for(int j=0;j<moving.size();j++){
            Part p=moving.get(j);
            p.now.transformPosition(p.bounds,p.lampCenterT);
        }
    }
    private void drawInstancesT(Part mesh,FloatBuffer poses,int count){
        if(count==0)return;
        glBindVertexArray(mesh.vao);
        for(int offset=0;offset<count;offset+=STEP_T){
            int n=Math.min(count-offset,STEP_T);
            poses.limit((offset+n)*16).position(offset*16);
            glUniformMatrix4fv(actorsT.u("uModel"),false,poses);
            glDrawElementsInstanced(GL_TRIANGLES,mesh.indexCount,GL_UNSIGNED_INT,0,n);
        }
    }
    private void castActorsT(Matrix4f project,int i,int f,float x,float y,float z,float range){
        int n=0,m=0;
        shaftsT.clear();spheresT.clear();
        for(int j=0;j<actorCountT;j++){
            JointT p=bodiesT[j];
            if(i>=0?!intersects(p.x-x,p.y-y,p.z-z,p.r,range,f):!project.testSphere(p.x,p.y,p.z,p.r*1.72f))continue;
            if(p.longEnough)p.shaft.get(16*n++,shaftsT);
            p.a.get(16*m++,spheresT);
            p.b.get(16*m++,spheresT);
        }
        if(m==0)return;
        glUseProgram(actorsT.id);
        uniform(actorsT.u("uLightViewProj"),project);
        drawInstancesT(cylinder,shaftsT,n);
        drawInstancesT(sphere,spheresT,m);
        glUseProgram(pShadow.id);
    }
    private void faceT(int slot){
        Part[] parts=facesT[slot];
        glActiveTexture(GL_TEXTURE0+8);
        for(int j=0;j<parts.length;j++){
            Part p=parts[j];
            glBindTexture(GL_TEXTURE_2D,shadeSheet(p));glBindVertexArray(p.faceVaoT);
            castFaceT(p,slot);endSheet(p);
        }
    }


// An immutable shadow draw is an ordered list of integer vertex numbers.
    // Store it once, even if it is shared by several lamps or light studies.
    // The local offset uses 16 bits iff the exact span fits, never a new mesh.
    private static final class FaceDataT {
        final int[] first=new int[LAMPS*6],base=new int[LAMPS*6];
        final int[] limits;
        FaceDataT(int[] counts){limits=counts;}
        void draw(int slot){
            int count=limits[slot+1]-limits[slot],b=base[slot];
            if(b<0)glDrawElements(GL_TRIANGLES,count,GL_UNSIGNED_INT,first[slot]);
            else if(b==0)glDrawElements(GL_TRIANGLES,count,GL_UNSIGNED_SHORT,first[slot]);
            else glDrawElementsBaseVertex(GL_TRIANGLES,count,GL_UNSIGNED_SHORT,first[slot],b);
        }
    }
    private long indexBeforeT,indexAfterT;
    private static final class FaceRefT {
        final int[] elements;
        final int from,base,offset;
        FaceRefT(int[] e,int start,int local,int bytes){elements=e;from=start;base=local;offset=bytes;}
    }
    private void packFacesT(Part p,int[] old,int[] current,int used){
        if(used==0&&old.length==0)return;
        // The build scratch and the collision-checked dictionary die here.
        var cache=new HashMap<Long,FaceRefT>();
        // CPU memory only. Full-size indices and their scratch can be
        // released before GL needs a small direct transfer buffer.
        int bytes=p.size/STRIDE<=65535?2:4;
        var payload=ByteBuffer.allocate((old.length+used)*bytes).order(java.nio.ByteOrder.nativeOrder());
        FaceDataT legacy=new FaceDataT(p.limitV),active=new FaceDataT(p.limit);
        for(int pass=0;pass<2;pass++){
            int[] indices=pass==0?old:current;
            FaceDataT pack=pass==0?legacy:active;
            for(int j=0;j<LAMPS*6;j++){
                int a=pack.limits[j],b=pack.limits[j+1];
                if(a==b)continue;
                int min=Integer.MAX_VALUE,max=0,hash=1;
                for(int k=a;k<b;k++){
                    int v=indices[k];
                    min=Math.min(min,v);max=Math.max(max,v);hash=hash*31+v;
                }
                long key=((long)(b-a)<<32)|(hash&0xffffffffL);
                FaceRefT hit=cache.get(key);
                if(hit!=null&&Arrays.equals(indices,a,b,hit.elements,hit.from,hit.from+b-a)){
                    pack.base[j]=hit.base;pack.first[j]=hit.offset;
                    continue;
                }
                int base=max<65535?0:max-min<65535?min:-1;
                if(base<0&&(payload.position()&2)!=0)payload.putShort((short)0);
                int offset=payload.position();
                pack.base[j]=base;pack.first[j]=offset;
                cache.put(key,new FaceRefT(indices,a,base,offset));
                if(base<0)for(int k=a;k<b;k++)payload.putInt(indices[k]);
                else for(int k=a;k<b;k++)payload.putShort((short)(indices[k]-base));
            }
        }
        indexBeforeT+=(long)(old.length+used)*4;
        indexAfterT+=payload.position();
        p.uploadT.packed=payload.flip();
        p.faceDataVT=legacy;p.faceDataT=active;
    }
    private static void castFaceT(Part p,int slot){
        if(p.faceDataT!=null)p.faceDataT.draw(slot);
        else glDrawElements(GL_TRIANGLES,p.limit[slot+1]-p.limit[slot],GL_UNSIGNED_INT,4L*p.limit[slot]);
    }


// Author 16 Dec. One texture and one indexed draw for the house and tree line.
    // The older studies retain the original yard in their original draw order.
    private Part firsLegacy,streetMesh;
    private Program streetPass,streetEarly;
    private String studyText(String name)throws IOException{return winterFiles.text("thaw",name);}
    private void copyTreePart(Part src,int cut,int start)throws IOException{
        int split=src.indexCount;
        int stop=src.size/STRIDE;
        // Locate the first trunk behind the utility poles, not individual branch tips.
        while(cut<stop&&src.data[cut*STRIDE+2]>-18*U)cut++;
        if(cut==stop||Math.abs(src.data[cut*STRIDE+1])>.015f)
            throw new IOException("Unexpected yard layout at the tree line");
        for(int j=start;j<src.indexCount;j++){
            if(src.indices[j]>=cut){split=j;break;}
        }
        if(split==src.indexCount||split%3!=0)throw new IOException("No original spruces");
        Part p=firsLegacy=new Part();
        p.outside=true;p.texture=src.texture;
        p.size=(stop-cut)*STRIDE;p.data=Arrays.copyOfRange(src.data,cut*STRIDE,src.size);
        p.finish=Arrays.copyOfRange(src.finish,cut,stop);
        p.indexCount=src.indexCount-split;p.indices=Arrays.copyOfRange(src.indices,split,src.indexCount);
        for(int j=0;j<p.indexCount;j++)if((p.indices[j]-=cut)<0)throw new IOException("Mixed tree index");
        src.size=cut*STRIDE;src.indexCount=split;
        still.add(p);
    }
    private void buildStreet() throws IOException{
        if(firsLegacy==null)throw new IOException("Missing original yard");
        File path=winterFiles.root;
        ByteBuffer b=ByteBuffer.wrap(Files.readAllBytes(new File(path,"street.bin").toPath()))
            .order(java.nio.ByteOrder.LITTLE_ENDIAN);
        int check=b.getInt(),n=b.getInt(),indices=b.getInt(),house=b.getInt();
        if(check!=0x3242524b||n<4||n>65535||indices<6||indices%3!=0||b.remaining()!=4L*(n*STRIDE+indices))
            throw new IOException("Bad yard mesh");
        Part p=streetMesh=new Part();
        p.outside=true;p.texture="winter.street";
        p.size=n*STRIDE;p.data=new float[p.size];p.finish=new byte[n];
        b.asFloatBuffer().get(p.data);b.position(b.position()+p.size*4);
        p.indexCount=indices;p.indices=new int[indices];b.asIntBuffer().get(p.indices);
        // Same top-first decoder and lifetime as the rest of the room (30 Dec 2026).
        pictures.put(p.texture,KnoxBarMesh.picture(new File(path,"canopy.png")));
        still.add(p);
    }
    private String noCard(String fs) throws IOException{
        return spanV(fs,"    if(depth>18.35){","    return base;","");
    }
    private void installStreet(String fs)throws IOException{
        String sky=noCard(shaderText.get("cycle-"+skyIV.frag))
            .replace("sky=mix(sky,trees*1.57,.82*tree1);","")
            .replace("sky=mix(sky,trees,max(copse*.85,tree2*.81));","")
            .replace("sky=mix(sky,trees*.85,.81*bough);","");
        pairVI(skyIV,skyIV.vert,sky);
        String code=fs.substring(0,fs.indexOf("uniform sampler2D uShadow;"))+"uniform vec3 uEye;\n"+studyText("facade.glsl");
        streetPass=materialT(code,"street");
        if(earlyT)streetEarly=materialT(depthT(code),"street-early");
    }
    private void paintStreet(Part p,boolean visible){
        boolean early=coveredT&&streetEarly!=null&&tuned;
        Program street=early?streetEarly:streetPass;
        if(early)glDepthMask(false);
        useRoom(street);
        uniform(street.u("uModel"),identity);
        uniform3(street.u("uNormalMat"),identity3);
        glUniform3f(street.u("uEye"),eye.x,eye.y,eye.z);
        bindTexture(12,p.textureId);glBindVertexArray(p.vao);
        if(visible)drawListT(p);else glDrawElements(GL_TRIANGLES,p.indexCount,GL_UNSIGNED_INT,0);
        if(early)glDepthMask(true);
    }
    private float throughWindow(){
        if(!winter()||eye.z>=-5.08f*U||eye.z<=-7.99f*U||target.z>=eye.z-.003f)return 0;
        float t=(-8.f*U-eye.z)/(target.z-eye.z);
        float x=(eye.x+(target.x-eye.x)*t)/U,y=(eye.y+(target.y-eye.y)*t)/U;
        float side=x<0?.75f-Math.abs(x+1.45f):.9f-Math.abs(x-1.5f);
        float edge=Math.min(side,.825f-Math.abs(y-1.675f));
        return BarWind.ease((edge-.059f)/.101f)*BarWind.ease((-eye.z/U-5.08f)/.76f);
    }


// Author 16 Dec. The original eight sheets are part of the static room.
    // Keep their positions, folds, indices and original UVs. One batch lets
    // VI sample a new edition per copy, while I-V still bind the room atlas.
    // Same remap and curled edges for colour, camera depth and cast shadows.
    private static String foldedSheets(String vertex){
        String body="""
            vec3 p = aPos;
            vUv = aUv;
            if(uLocalPage!=0){
                vec2 page;
                int id;
                if(uLocalPage==3){
                    id=32+gl_VertexID/192;
                    page=clamp((aUv-vec2(.289551,.031738))/vec2(.061523,.045899),0.,1.);
                    vUv=vec2((float(id-32)+.038+.924*page.x)*.125,(8.035+.93*page.y)/9.);
                }else{
                    id=39+uLocalPage;
                    float t=aPos.x/uFlutter.z;
                    page=vec2(.5+aPos.z*(id==40?1.:-1.)/.459016,id==40?1.-t:t);
                    vUv=vec2((7.06+.88*page.x)/8.,(id==40?.017+.34*page.y:.405+.346*page.y)/4.5);
                }
                // The route map's left corner sits under a loose newspaper.
                vec2 corner=abs(page-vec2(id==40?1.:float(id&1),float((id>>1)&1)));
                float lip=max(0.,1.-(corner.x+corner.y)*3.3);
                float crease=max(0.,1.-8.*abs(page.y-(104.+float(id%4)*19.)/256.));
                p.y+=.013*lip*lip+.003*crease;
            }
            """;
        vertex=patchIV(vertex,"void main()","uniform int uLocalPage; void main()");
        return patchIV(patchIV(vertex,"vUv = aUv;",""),"vec3 p = aPos;",body);
    }
    private int shadeSheet(Part p){
        if(p!=copies&&p.paperVI==null)return p.textureId;
        if(!winter())return p.textureId;
        glUniform1i(pShadow.u("uLocalPage"),p==copies?3:p.base.m30()<1.8f*U?1:2);
        return debrisVI.part.textureId;
    }
    private void endSheet(Part p){
        if((p==copies||p.paperVI!=null)&&winter())glUniform1i(pShadow.u("uLocalPage"),0);
    }
    private Part copies;
    private void groupCopies(Part room,int first,int indexStart)throws IOException{
        int begin=-1,last=-1,vertices=0;
        for(int i=first;i<room.size/STRIDE;i++){
            int off=i*STRIDE;
            float u=room.data[off+6],v=room.data[off+7];
            if(u<.28954f||u>.35109f||v<.03172f||v>.07765f)continue;
            if(begin<0)begin=i;
            last=i;vertices++;
        }
        if(vertices==0||last-begin+1!=vertices||vertices%8!=0)
            throw new IOException("Unexpected floor prints "+vertices+" "+begin+" "+last);
        Part paper=copies=new Part();
        paper.texture=room.texture;
        paper.data=Arrays.copyOfRange(room.data,begin*STRIDE,(last+1)*STRIDE);
        paper.size=paper.data.length;
        paper.finish=Arrays.copyOfRange(room.finish,begin,last+1);
        paper.indices=new int[8*8*6*6];
        int dest=indexStart;
        for(int j=indexStart;j<room.indexCount;j++){
            int k=room.indices[j];
            if(k>=begin&&k<=last)paper.indices[paper.indexCount++]=k-begin;
            else room.indices[dest++]=k;
        }
        if(paper.indexCount!=paper.indices.length||vertices!=8*192)
            throw new IOException("Floor sheets "+vertices+" "+paper.indexCount);
        room.indexCount=dest;
        still.add(paper);
    }

}
