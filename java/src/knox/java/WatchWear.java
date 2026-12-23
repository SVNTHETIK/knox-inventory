package knox.java;

import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import org.lwjgl.BufferUtils;
import static java.lang.Math.*;
import static org.lwjgl.opengl.GL33.*;

// 18 Dec, author. Fixed marks in material space. Only the moving LCD ink
// is redrawn when the minute changes. No time-based noise on the glass.
final class WatchWear {
    private static int grit(int x,int y){
        int n=x*374761393+y*668265263;
        n=(n^(n>>>13))*1274126177;
        return (n^(n>>>16))&255;
    }
    private static int mix(int a,int b,int t){
        int s=256-t;
        return ((((a&0xff00ff)*s+(b&0xff00ff)*t)>>>8)&0xff00ff)
             | ((((a&0xff00)*s+(b&0xff00)*t)>>>8)&0xff00);
    }

    // One texel per quarter millimetre. The chamfers take the knocks,
    // the inset around the glass collects dirt. The rubber never exposes metal.
    private static final java.util.Map<Integer,ByteBuffer> paints=new java.util.HashMap<>();
    static final int CASE_W=72,CASE_H=68;
    static int finish(int paint,boolean strap){
        int width=strap?96:CASE_W*4,height=strap?176:CASE_H*4;
        ByteBuffer pixels=paints.computeIfAbsent(strap?~paint:paint|0x1000000,k->paintSurface(paint,strap));
        int id=WatchGL.texture();
        glTexImage2D(GL_TEXTURE_2D,0,GL_SRGB8_ALPHA8,width,height,0,GL_RGBA,GL_UNSIGNED_BYTE,pixels);
        glGenerateMipmap(GL_TEXTURE_2D);
        return id;
    }
    private static ByteBuffer paintSurface(int paint,boolean strap){
        int width=strap?96:CASE_W*4,height=strap?176:CASE_H*4;
        ByteBuffer pixels=BufferUtils.createByteBuffer(width*height*4).order(ByteOrder.BIG_ENDIAN);
        for(int y=0;y<height;y++)for(int x=0;x<width;x++){
            int u=abs(x-width/2),v=abs(y-height/2);
            int grain=grit(x,y);
            int patch=(grit(x/4,y/3)+grit((x+3)/9,(y+2)/6)+grain/2)*2/5;
            int color=mix(paint,0x151411,18+grain/9);
            if(strap){
                int edge=min(x,width-1-x);
                int groove=(v+8)%16;
                if(groove<4)color=mix(color,0x17130e,65+grain/4);
                if(groove==4||groove==5)color=mix(color,0x92846c,25+patch/5);
                if(edge<6&&patch>113)color=mix(color,0x907e65,patch/2);
                if(edge<2&&grain>88)color=mix(color,0xc0ad8e,80);
                if((x+3*y)%53==0&&patch>166)color=mix(color,0xaba28b,72);
            }else{
                int bevel=max(max(u-80,v-70),u+v-138);
                int corner=max(max(u-91,v-79),u+v-151);
                if(bevel<0)color=mix(color,0x39271a,42+grain/5);
                if(patch>154)color=mix(color,0x735033,(patch-100)/2);
                // Irregular islands of exposed metal with a darker broken lip.
                // Offset each layer so a nick never continues across the trim.
                int sx=x+(paint&63),sy=y+((paint>>8)&63);
                int cellX=sx/9,cellY=sy/9;
                int seed=grit(cellX,cellY);
                boolean impact=x<width/2&&y<height/2&&abs(u-86)+abs(v-65)<20;
                int chance=impact?186:abs(corner)<6?94:abs(bevel)<4?66:22;
                if(seed<chance){
                    int dx=sx%9-2-grit(cellX+91,cellY)%5;
                    int dy=sy%9-2-grit(cellX,cellY+71)%5;
                    int chip=2+seed%5+(impact?3:0)-dx*dx-2*dy*dy+grain/48-3;
                    if(chip>=-2)color=mix(color,0x221b16,130);
                    if(chip>0)color=mix(color,dy<0?0xc0b292:0x928672,112+grain/4);
                }
            }
            pixels.putInt((color<<8)|255);
        }
        return pixels.flip();
    }

    private static final int[][] CRACK={
        {1,25, 9,27, 16,23, 24,24, 35,20, 43,22, 56,19, 61,21, 76,17},
        {9,27, 14,34, 11,42, 13,47, 9,57, 11,64},
        {16,23, 16,18, 24,13},
        {9,27, 6,20, 8,14, 4,8},
        {11,42, 4,46, 1,53},
        {43,22, 51,27, 61,27, 69,33, 75,34, 82,42}
    };
    private static void fleck(ByteBuffer b,int x,int y,int rgb,int strength){
        int at=4*(y*Dial.W+x);
        int old=b.getInt(at)>>>8;
        if(old!=(Dial.INK>>>8))b.putInt(at,(mix(old,rgb,strength)<<8)|255);
    }
    static void glass(ByteBuffer b){
        for(int y=0;y<Dial.H;y++)for(int x=0;x<Dial.W;x++){
            int edge=min(min(x,147-x),min(y,127-y));
            int dust=grit(x,y);
            if(edge<5)fleck(b,x,y,0x382a1c,(5-edge)*19+dust/5);
            if(y<18||y>118){
                if(dust>212)fleck(b,x,y,0x322c21,dust/2);
                if((x+3*y)%67==0)fleck(b,x,y,0xb6ac94,70);
            }
            if(x<12&&abs(y-26)<(12-x)/2+1&&dust>62)
                fleck(b,x,y,dust>168?0xc2c4ac:0x151d1d,170);
        }
        // 18 Dec, author. Small LCD bleed under the chipped corner.
        for(int y=24;y<=39;y++)for(int x=7;x<=17;x++){
            int dx=x-8,dy=y-27;
            int stain=166-2*dx*dx-dy*dy-grit(x,y)/6;
            if(stain>0)fleck(b,x,y,0x293133,stain);
        }
        fleck(b,9,28,0x152124,255);fleck(b,10,28,0x152124,255);
        fleck(b,10,29,0x152124,255);fleck(b,13,31,0x1b2929,235);
        fleck(b,15,34,0x243132,211);
        // Each fracture has a dark lip and a thinner light-catching edge.
        for(int[] line:CRACK)for(int i=2;i<line.length;i+=2){
            int x=line[i-2],y=line[i-1],dx=line[i]-x,dy=line[i+1]-y;
            int steps=max(abs(dx),abs(dy));
            for(int k=0;k<steps;k++){
                int px=x+round((float)dx*k/steps),py=y+round((float)dy*k/steps);
                int gain=164-112*i/line.length;
                fleck(b,px,py,0x172221,gain);
                fleck(b,px+(abs(dy)>abs(dx)?1:0),py+(abs(dy)>abs(dx)?0:1),0xe2edda,gain*2/3);
            }
        }
    }
}
