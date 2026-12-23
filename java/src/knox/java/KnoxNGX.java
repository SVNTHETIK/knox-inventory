package knox.java;

import java.nio.file.Files;
import java.nio.file.Path;
import java.security.MessageDigest;
import java.util.HexFormat;
import static org.lwjgl.opengl.GL33.*;

/** Knox D3D11/GL bridge. Validate both sidecars before loading any native code.
 * The NGX feature can warm up in the loader, WGL ownership stays on the draw thread. */
final class KnoxNGX implements Neural.Reconstructor {
    private static native long create(String folder,String cache,int w,int h,int ow,int oh,int scale);
    private static native boolean attach(long ptr,int[] names);
    private static native boolean access(long ptr,boolean acquire);
    private static native int run(long ptr,float dx,float dy,boolean reset);
    private static native void destroy(long ptr);
    static final String BRIDGE="CBD1D8781A8A52B53566245B932C0A705D33457349D8093460D5BD1AD2E19C71";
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
            Path path=Path.of(home,"KnoxInventory","ngx");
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
    private void lock(boolean acquire){
        if(!access(session,acquire))throw new IllegalStateException("WGL transfer ownership");
    }
    public int resolve(Neural n,int src,int z,int mv){
        if(display==0){
            glGenTextures(shared);
            if(!attach(session,shared))throw new IllegalStateException("WGL/D3D11 resource sharing");
            display=WinterUpscale.texture(n.ow,n.oh,GL_RGBA16F);
        }
        lock(true);
        try{
            Neural.copy(src,shared[0],w,h);
            Neural.copy(z,shared[1],w,h);
            Neural.copy(mv,shared[2],w,h);
        }finally{lock(false);}
        int result=run(session,n.offsetX,n.offsetY,n.resetFrame);
        if(result!=0)throw new IllegalStateException("DLSS evaluation 0x"+Integer.toHexString(result));
        lock(true);
        try{Neural.copy(shared[3],display,n.ow,n.oh);}
        finally{lock(false);}
        return display;
    }
    public void close(){
        if(session!=0){destroy(session);session=0;}
        if(shared[0]!=0)glDeleteTextures(shared);
        if(display!=0)glDeleteTextures(display);
    }
}
