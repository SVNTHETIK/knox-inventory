package knox.java;

import java.nio.file.Files;
import java.nio.file.Path;
import java.security.MessageDigest;
import java.util.HexFormat;
import static org.lwjgl.opengl.GL33.*;
import static org.lwjgl.opengl.EXTMemoryObject.*;
import static org.lwjgl.opengl.EXTMemoryObjectWin32.*;
import static org.lwjgl.opengl.EXTWin32KeyedMutex.*;

/** Knox D3D11/GL bridge. Validate both sidecars before loading any native code.
 * The NGX feature can warm up in the loader, GL imports stay on the draw thread. */
final class KnoxNGX implements Neural.Reconstructor {
    private static native long create(String folder,String cache,int w,int h,int ow,int oh,int scale);
    private static native long imageHandle(long ptr,int index);
    private static native int run(long ptr,float dx,float dy,boolean reset);
    private static native void destroy(long ptr);
    static final String BRIDGE="0A16588DA131A8E9AAC04F98D942F9E37DB14F453CBDF7118BD012FE4B293F48";
    static final String RUNTIME="D00B5B0AB29C3CA101B70C3A5ECB3A01B7EF33766A3383A28A18623083E6123E";
    private static Path loaded;
    static void verify(Path dll,String hash) throws Exception {
        MessageDigest sha=MessageDigest.getInstance("SHA-256");
        try(var in=Files.newInputStream(dll)){
            byte[] buf=new byte[65536];
            for(int n;(n=in.read(buf))>0;)sha.update(buf,0,n);
        }
        if(!hash.equalsIgnoreCase(HexFormat.of().formatHex(sha.digest())))
            throw new IllegalStateException("Knox DLSS component mismatch: "+dll);
    }
    private static synchronized void load(Path folder){
        if(folder.equals(loaded))return;
        if(loaded!=null)throw new IllegalStateException("Different Knox native directory");
        try{
            Path bridge=folder.resolve("KnoxNGX.dll");
            verify(bridge,BRIDGE);
            verify(folder.resolve("nvngx_dlss.dll"),RUNTIME);
            System.load(bridge.toAbsolutePath().toString());
            loaded=folder;
        }catch(Exception e){throw new IllegalStateException(e);}
    }
    // PZ Workshop forbids native libraries. Only the optional, separately
    // installed Windows package is eligible. Never search for other mods.
    static Path directory(){
        try{
            String home=System.getenv("LOCALAPPDATA");
            if(home==null || home.isBlank())return null;
            // Separate ABI: Workshop versions using WGL keep their own pair.
            Path path=Path.of(home,"KnoxInventory","ngx2");
            return path.isAbsolute()?path:null;
        }catch(SecurityException | java.nio.file.InvalidPathException denied){return null;}
    }
    static boolean available(Path folder){
        return folder!=null && System.getProperty("os.name","").startsWith("Windows")
            && System.getProperty("os.arch","").equals("amd64")
            && Files.isRegularFile(folder.resolve("KnoxNGX.dll"))
            && Files.isRegularFile(folder.resolve("nvngx_dlss.dll"));
    }
    private final Path folder;
    private long session;
    private int w,h,display;
    private final int[] shared=new int[4];
    private final int[] memory=new int[4];
    KnoxNGX(Path folder){this.folder=folder;}
    public int width(){return w;}
    public int height(){return h;}
    public void open(int ow,int oh,int scale){
        load(folder);
        w=Math.max(1,Math.round(ow*scale*.01f)); h=Math.max(1,Math.round(oh*scale*.01f));
        long id=create(folder.toAbsolutePath().toString(),System.getProperty("java.io.tmpdir"),w,h,ow,oh,scale);
        if(id<=0)throw new IllegalStateException("NGX initialisation 0x"+Long.toHexString(-id));
        session=id;
    }
    // Author, 26 Dec 2026: import once, no WGL registration to undo on exit.
    private void attach(Neural n){
        int saved=glGetInteger(GL_TEXTURE_BINDING_2D);
        try {
            glGenTextures(shared);
            glCreateMemoryObjectsEXT(memory);
            for(int i=0;i<4;i++){
                long handle=imageHandle(session,i);
                if(handle==0||memory[i]==0)throw new IllegalStateException("Missing shared DLSS image");
                glMemoryObjectParameteriEXT(memory[i],GL_DEDICATED_MEMORY_OBJECT_EXT,GL_TRUE);
                glImportMemoryWin32HandleEXT(memory[i],0,GL_HANDLE_TYPE_D3D11_IMAGE_EXT,handle);
                glBindTexture(GL_TEXTURE_2D,shared[i]);
                int format=i==1?GL_R32F:i==2?GL_RG16F:GL_RGBA16F;
                glTexStorageMem2DEXT(GL_TEXTURE_2D,1,format,i==3?n.ow:w,i==3?n.oh:h,memory[i],0);
                if(glGetTexLevelParameteri(GL_TEXTURE_2D,0,GL_TEXTURE_WIDTH)!=(i==3?n.ow:w))
                    throw new IllegalStateException("DLSS image import "+i);
            }
            display=WinterUpscale.texture(n.ow,n.oh,GL_RGBA16F);
        }finally{glBindTexture(GL_TEXTURE_2D,saved);}
    }
    private void copy(int i,int src,int dst,int width,int height){
        if(!glAcquireKeyedMutexWin32EXT(memory[i],i==3?1:0,1000))
            throw new IllegalStateException("DLSS image acquire "+i);
        try{Neural.copy(src,dst,width,height);}
        finally{
            // NVIDIA 621.47 returns false even on a successful release.
            // Require the new key at the next acquire on the other API.
            glReleaseKeyedMutexWin32EXT(memory[i],i==3?0:1);
        }
    }
    public int resolve(Neural n,int src,int z,int mv){
        if(display==0)attach(n);
        copy(0,src,shared[0],w,h);
        copy(1,z,shared[1],w,h);
        copy(2,mv,shared[2],w,h);
        glFlush();
        int result=run(session,n.offsetX,n.offsetY,n.resetFrame);
        if(result!=0)throw new IllegalStateException("DLSS evaluation 0x"+Integer.toHexString(result));
        copy(3,shared[3],display,n.ow,n.oh);
        return display;
    }
    public void close(){
        // Neural.closeSR has finished GL work. Drop import references before
        // closing NT handles. A cancelled background setup has no GL objects.
        try{
            for(int i=0;i<4;i++){
                if(shared[i]!=0){glDeleteTextures(shared[i]);shared[i]=0;}
                if(memory[i]!=0){glDeleteMemoryObjectsEXT(memory[i]);memory[i]=0;}
            }
            if(display!=0){glDeleteTextures(display);display=0;}
        }finally{
            if(session!=0){destroy(session);session=0;}
        }
    }
}
