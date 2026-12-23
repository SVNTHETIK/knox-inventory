import java.io.File;
import java.io.ByteArrayInputStream;
import java.util.Random;
import javax.sound.sampled.*;

// 18 Dec, author. Export the approved K-92 Foley from the project root.
class WatchAudio {
    public static void main(String[] args) throws Exception {
        File dir=new File("42/media/sound/knox_watch");
        dir.mkdirs();
        AudioFormat format=new AudioFormat(44100,16,1,true,false);
        for(int i=0;i<4;i++){
            byte[] pcm=wave(i);
            try(var source=new AudioInputStream(new ByteArrayInputStream(pcm),format,pcm.length/2)){
                AudioSystem.write(source,AudioFileFormat.Type.WAVE,new File(dir,i+".wav"));
            }
        }
    }
    static byte[] wave(int id){
        boolean fabric=id==0||id==3;
        Random r=new Random(606+id);
        int n=(int)(44100*(fabric?1.32:.17));
        byte[] pcm=new byte[n*2];double low=0,high=0;
        for(int i=0;i<n;i++){
            double t=i/44100.,noise=r.nextGaussian(),v;
            low+=.052*(noise-low);high+=.37*(noise-high);
            if(fabric){
                double a=(t-(id==0?.34:.24))/.155,b=(t-(id==0?.92:.78))/.17;
                v=(high-low)*(.062*Math.exp(-a*a)+.043*Math.exp(-b*b))*(.86+.14*Math.sin(t*82));
            }else{
                v=.19*noise*Math.exp(-t*460)+.12*Math.sin(9050*t)*Math.exp(-t*190);
                if(t>.083)v+=.083*noise*Math.exp(-430*(t-.083));
                if(id==2&&t>.019&&t<.087)v+=.068*Math.sin(2*Math.PI*3200*t)*Math.min(1,Math.min(t-.019,.087-t)*350);
            }
            int q=(int)(Math.tanh(v)*32767);
            pcm[i*2]=(byte)q;pcm[i*2+1]=(byte)(q>>8);
        }
        return pcm;
    }
}
