package knox.java;

import java.nio.*;
import static org.lwjgl.opengl.GL33.*;

// 18 Dec, author. Small printed surround and a two-line segmented LCD.
final class Dial {
    static final int W=148,H=128;
    static final int BACKLIGHT=3,NEXT_MODE=4;
    static final float SURFACE=30.6f,KEY_Y=11,KEY_Z=24,KEY_HEIGHT=5.6f,KEY_DEPTH=4;
    static final int X=93,Y=35,STEP=13,BOX_W=10,BOX_H=7;
    // 18 Dec, author. Small hit slop around the printed marks, never overlapping.
    static int pick(float u,float v){
        int i=(int)Math.floor((u-X+1.5f)/STEP);
        if(i>=0&&i<3&&v>=Y-2&&v<=Y+BOX_H+2)return i;
        // 18 Dec, author. Only the LCD, excluding the printed surround.
        return u>=7&&u<141&&v>=24&&v<114?BACKLIGHT:-1;
    }
    static final int[] digits={63,6,91,79,102,109,125,7,127,111};
    static final String letters="REALCYSVKNOX";
    static final int[] glyphs={0x75765,0x74747,0x75755,0x44447,0x74447,0x55222,0x74717,0x55552,
        0x55655,0x57775,0x75557,0x55255};
    final ByteBuffer pixels=org.lwjgl.BufferUtils.createByteBuffer(W*H*4).order(ByteOrder.BIG_ENDIAN);
    static final int INK=0x18251eff, AMBER=0xd77737ff, CREAM=0xc9bd9aff;
    int last=-1, lastMode=-1;
    void bar(int x,int y,int w,int h,int color){
        for(int r=y;r<y+h;r++)for(int c=x;c<x+w;c++)pixels.putInt((r*W+c)*4,color);
    }
    void text(String label,int x,int top,int unit,int color){
        for(int i=0;i<label.length();i++){
            int glyph=glyphs[letters.indexOf(label.charAt(i))];
            for(int y=0;y<5;y++)for(int j=0;j<3;j++)
                if((glyph&(4>>j)<<((4-y)*4))!=0)bar(x+(i*4+j)*unit+(color==CREAM?(4-y)/2:0),top+y*unit,unit+(color==CREAM?1:0),unit,color);
        }
    }
    void digit(int n,int x){
        int bits=digits[n];
        if((bits&1)!=0)bar(x+2,57,18,4,INK);
        if((bits&2)!=0)bar(x+18,61,4,17,INK);
        if((bits&4)!=0)bar(x+18,82,4,17,INK);
        if((bits&8)!=0)bar(x+2,99,18,4,INK);
        if((bits&16)!=0)bar(x,82,4,17,INK);
        if((bits&32)!=0)bar(x,61,4,17,INK);
        if((bits&64)!=0)bar(x+2,78,18,4,INK);
    }
    static int segments(int minute,int mode,int saved){
        if(mode!=1)return -1; // 18 Dec, author: only CYCLE has an hour track.
        // Nearest three-minute division, including full scale at :59.
        return (minute%60+1)/3;
    }
    void update(int minute,int mode,int saved){
        int code=minute+1440*mode;
        if(last==code)return;
        last=code;
        // 21 Dec, author. During scrubbing only the four digits and progress track change.
        boolean repaint=mode!=lastMode;
        lastMode=mode;
        if(repaint) surround(mode);
        else bar(17,57,114,46,0xaab99bff);
        digit(minute/600,17);digit(minute/60%10,45);
        digit(minute%60/10,81);digit(minute%10,109);
        bar(72,69,4,5,INK);bar(72,86,4,5,INK);
        int filled=segments(minute,mode,saved);
        if(filled>=0)for(int i=0;i<20;i++)
            bar(15+i*6,106,4,4,i<filled?INK:0x85947dff);
        int row=repaint?0:57;
        pixels.position(row*W*4);
        glTexSubImage2D(GL_TEXTURE_2D,0,0,row,W,repaint?H:54,GL_RGBA,GL_UNSIGNED_BYTE,pixels);
        pixels.position(0);
    }
    private void surround(int mode){
        pixels.clear();
        for(int i=0;i<W*H;i++)pixels.putInt(0x212624ff);
        pixels.flip();
        text("KNOX",10,6,2,CREAM);
        for(int y=0;y<10;y++){
            int slant=(9-y)/2;
            bar(46+slant,6+y,61,1,0x4c514bff);
            for(int j=0;j<3;j++)
                bar(109+slant+9*j,6+y,7,1,j==0?0x873f30ff:j==1?AMBER:0xd8ae64ff);
        }
        bar(4,21,140,96,0x101414ff);bar(7,24,134,90,0xaab99bff);
        text(Watch.names[mode],19,31,3,INK);
        for(int i=0;i<3;i++)bar(X+STEP*i,Y,BOX_W,BOX_H,i==mode?INK:0x85947dff);
        bar(16,50,116,1,0x53624fff);
        bar(10,121,44,2,0x52646aff);bar(94,121,44,2,0x52646aff);
        for(int i=0;i<5;i++)bar(60+i*6,120,4,4,i==2?AMBER:0x6a8086ff);
        WatchWear.glass(pixels);
    }
}
