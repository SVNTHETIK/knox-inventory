package knox.java;

import java.util.ArrayList;
import org.joml.Matrix4f;
import org.joml.Vector3f;
import static java.lang.Math.*;
import static org.lwjgl.opengl.GL33.*;

final class WatchGL {
    final ArrayList<WatchShape> shapes=new ArrayList<>();
    WatchShape mesh(){var s=new WatchShape();shapes.add(s);return s;}
    final WatchArms arms;
    final WatchShape[] actor=new WatchShape[4];
    static final float KEY_WIDTH=2.8f, KEY_EDGE=24.65f, KEY_TRAVEL=.92f;
    final WatchShape band=mesh().band(), body=mesh().housing(),
        border=mesh().box(42,37.4,1.8,4.2,.6),rim=mesh().box(40.9,36.3,2,3.8,.85),
        lug=mesh().box(20,1.6,1,.65,.25),
        glass=mesh().dial(),key=mesh().box(KEY_WIDTH,Dial.KEY_HEIGHT,Dial.KEY_DEPTH,.85,.38);
    int strapPaint,shellPaint,rimPaint,trimPaint;
    final int skin=texture(),cloth=texture();
    final int prog=glCreateProgram(),face=texture();
    // Old DEV instances can still own the previous full-screen targets.
    private int tex,fb,col,depth,foreground,resolved;
    final Matrix4f basis=new Matrix4f(),world=new Matrix4f();
    final org.joml.Matrix3f normal=new org.joml.Matrix3f();
    final float[] priorTint=new float[4],priorFinish=new float[4];
    int model,normalMat,emit,white,spillModel,spillVP,spillAt,spillLight;
    // 18 Dec, author. The light follows the rectangular LCD in wrist space.
    final Matrix4f toDial=new Matrix4f(),localDial=new Matrix4f();
    int flareMode,flareAspect,flareScene,flareDepth;
    float lamp,night;
    WatchPose state;
    final Dial dial=new Dial();
    final Matrix4f wrist=new Matrix4f(),m=new Matrix4f(),hand=new Matrix4f();
    final Vector3f contact=new Vector3f();
    final float[] values=new float[16],normals=new float[9];
    static int texture(){
        int t=glGenTextures();glActiveTexture(GL_TEXTURE0+12);glBindTexture(GL_TEXTURE_2D,t);
        glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MIN_FILTER,GL_LINEAR_MIPMAP_LINEAR);
        glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MAG_FILTER,GL_LINEAR);
        glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_WRAP_S,GL_CLAMP_TO_EDGE);
        glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_WRAP_T,GL_CLAMP_TO_EDGE);return t;
    }
    void shader(int type,String src){
        int id=glCreateShader(type);glShaderSource(id,src);glCompileShader(id);
        if(glGetShaderi(id,GL_COMPILE_STATUS)==0){
            String log=glGetShaderInfoLog(id);glDeleteShader(id);throw new IllegalStateException(log);
        }
        glAttachShader(prog,id);glDeleteShader(id);
    }
    void atlas(int id,KnoxBarMesh.Picture photo){
        glBindTexture(GL_TEXTURE_2D,id);
        glTexImage2D(GL_TEXTURE_2D,0,GL_SRGB8_ALPHA8,photo.width,photo.height,0,GL_RGBA,GL_UNSIGNED_BYTE,photo.pixels);
        glGenerateMipmap(GL_TEXTURE_2D);
    }
    WatchGL(WatchArms arms){
        this.arms=arms;
    }
    void init(){
        atlas(skin,arms.skin);atlas(cloth,arms.cloth);
        strapPaint=WatchWear.finish(0x383b38,true);
        shellPaint=WatchWear.finish(0x46514f,false);
        rimPaint=WatchWear.finish(0x292f2e,false);
        trimPaint=WatchWear.finish(0xa38c65,false);
        for(int i=0;i<4;i++)actor[i]=mesh().upload(arms.data[i],arms.indices[i],12);
        glBindTexture(GL_TEXTURE_2D,face);
        glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MAG_FILTER,GL_NEAREST);
        glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MIN_FILTER,GL_LINEAR);
        glTexImage2D(GL_TEXTURE_2D,0,GL_SRGB8_ALPHA8,Dial.W,Dial.H,0,GL_RGBA,GL_UNSIGNED_BYTE,0L);
        shader(GL_VERTEX_SHADER,"""
            #version 330 core
            layout(location=0) in vec3 vertex;
            layout(location=1) in vec3 normal;
            uniform mat4 model,vp,relative;
            uniform bool lens;
            uniform sampler2D scene,depthMap;
            uniform vec3 lcd;
            uniform float aspect;
            out vec3 point,facing;
            out vec2 offset;
            flat out float visibility;
            void main(){
                if(lens){
                    vec2 uv=vec2((gl_VertexID<<1)&2,gl_VertexID&2);
                    gl_Position=vec4(uv*2.-1.,0.,1.);
                    offset=(uv-lcd.xy)*vec2(aspect,1.);
                    float ambient=0.,openArea=0.;
                    for(int i=0;i<8;i++){
                        float a=float(i)*.78539816;
                        vec2 dir=vec2(cos(a)/aspect,sin(a));
                        vec3 sampleRGB=textureLod(scene,clamp(lcd.xy+dir*.22,.01,.99),0.).rgb;
                        ambient+=dot(sampleRGB,vec3(.2126,.7152,.0722));
                        float z=textureLod(depthMap,lcd.xy+dir*.046,0.).r;
                        openArea+=1.-smoothstep(.007,.028,abs(z-lcd.z));
                    }
                    visibility=(1.-smoothstep(.12,.43,ambient*.125))*openArea*.125;
                    return;
                }
                point=(relative*vec4(vertex,1.)).xyz-vec3(0,0,29.3);
                facing=mat3(relative)*normal;
                gl_Position=vp*(model*vec4(vertex,1.));
            }
            """);
        shader(GL_FRAGMENT_SHADER,"""
            #version 330 core
            in vec3 point,facing;
            in vec2 offset;
            flat in float visibility;
            uniform bool lens;
            uniform vec3 lcd;
            uniform float light,aspect;
            out vec4 color;
            void main(){
                if(lens){
                    // Broad veiling glare, a faint horizontal streak and a
                    // defocused internal reflection across the optical axis.
                    vec2 axis=(.5-lcd.xy)*vec2(aspect,1.);
                    vec2 ghost=offset-1.65*axis;
                    float r2=dot(offset,offset);
                    float halo=.048*exp(-38.*r2)+.052*exp(-120.*r2);
                    float streak=.038*exp(-9.*offset.x*offset.x-1900.*offset.y*offset.y);
                    float echo=.024*exp(-115.*dot(ghost,ghost))*smoothstep(.03,.16,length(axis));
                    float keep=smoothstep(.058,.145,sqrt(r2));
                    vec3 glare=vec3(.38,1.,.72)*(halo+streak)+vec3(.42,.88,1.)*echo;
                    color=vec4(glare*(light*visibility*keep),0.);
                    return;
                }
                // Integrate four areas of the emitting rectangle. Wrap just
                // the diffuse return around the case, never a specular rim.
                vec3 n=normalize(facing);
                float received=0.;
                for(int i=0;i<4;i++){
                    vec3 d=vec3((i&1)==0?-8.:8.,(i&2)==0?-5.:5.,0.)-point;
                    float dist2=dot(d,d);
                    vec3 dir=d*inversesqrt(dist2+16.);
                    float incidence=max(0.,dot(n,dir)*.8+.2);
                    float outgoing=smoothstep(-6.,10.,point.z)*(.48+.52*max(0.,-dir.z));
                    received+=incidence*outgoing*155./(dist2+390.);
                }
                float bounce=.12*exp(-.037*length(point))*smoothstep(-35.,0.,point.z);
                color=vec4(vec3(.047,.175,.094)*light*(received+bounce),0.);
            }
            """);
        glLinkProgram(prog);
        if(glGetProgrami(prog,GL_LINK_STATUS)==0)throw new IllegalStateException(glGetProgramInfoLog(prog));
        spillModel=glGetUniformLocation(prog,"model");spillVP=glGetUniformLocation(prog,"vp");
        sourceAt=glGetUniformLocation(prog,"lcd");
        flareMode=glGetUniformLocation(prog,"lens");flareAspect=glGetUniformLocation(prog,"aspect");
        flareScene=glGetUniformLocation(prog,"scene");flareDepth=glGetUniformLocation(prog,"depthMap");
        spillAt=glGetUniformLocation(prog,"relative");spillLight=glGetUniformLocation(prog,"light");
    }

    private int sourceAt;
    void glare(int width,int height,int depth){
        float amount=lamp*night*(1-.82f*s(.17,.96,state.glance))*s(.55,.95,wrist.m22());
        if(amount<.001f)return;
        glUseProgram(prog);
        glUniform1i(flareMode,1);
        glUniform1i(flareScene,8);
        glActiveTexture(GL_TEXTURE0+9);glBindTexture(GL_TEXTURE_2D,depth);
        glUniform1i(flareDepth,9);
        glUniform1f(flareAspect,(float)width/height);
        glUniform1f(spillLight,amount);
        glUniform3f(sourceAt,contact.x,contact.y,contact.z);
        glEnable(GL_BLEND);glBlendFunc(GL_ONE,GL_ONE);
        glDrawArrays(GL_TRIANGLES,0,3);
        glDisable(GL_BLEND);
    }

    // Same view, HDR target and surface program as any moving object. Compensate
    // for the walk's wider lens so the approved wrist framing stays constant.
    void draw(Matrix4f view,Matrix4f projection,Matrix4f vp,int width,int height,int white,
              int model,int normalMat,int emit,float daylight){
        this.model=model;this.normalMat=normalMat;this.emit=emit;this.white=white;
        float span=max(86f,118f*height/width);
        float scale=430f/(span*projection.m11());
        basis.set(view).invertAffine().scale(KnoxBarFrame.U*.001f).translate(0,0,-430)
             .scale(scale,scale,1);
        glActiveTexture(GL_TEXTURE0+12);
        glBindTexture(GL_TEXTURE_2D,face);
        dial.update(state.minute,state.mode,state.saved);
        if(remembered!=state.anchor){remember();remembered=state.anchor;}
        lamp=(float)state.light;night=1-s(.03,.52,daylight);
        glGetVertexAttribfv(3,GL_CURRENT_VERTEX_ATTRIB,priorTint);
        glGetVertexAttribfv(4,GL_CURRENT_VERTEX_ATTRIB,priorFinish);
        glVertexAttrib1f(4,0);
        try {
            if(state.phase<=0 && inspected!=null){
                lamp=0;
                inspect(inspected);
                return;
            }
            pose(state,span);
            if(state.input!=null&&state.opening&&state.phase>=1)
                state.input.project(vp,basis.mul(wrist,world).translate(0,0,Dial.SURFACE));
            if(lamp>.001f){
                glUseProgram(prog);
                glUniformMatrix4fv(spillVP,false,vp.get(values));
                glUniform1i(flareMode,0);
                toDial.set(wrist).invertAffine();
                basis.mul(wrist,world).transformPosition(0,-1.7f,30.6f,contact);
                vp.transformProject(contact);
                contact.mul(.5f).add(.5f,.5f,.5f);
                glUniform1f(spillLight,lamp*(.16f+.84f*night));
                glEnable(GL_BLEND);glBlendFunc(GL_ONE,GL_ONE);
                glDepthMask(false);
                spill(actor[0],at(34,-4,3));spill(actor[1],hand);
                glDepthMask(true);glDisable(GL_BLEND);
            }
        }finally{
            glVertexAttrib4fv(3,priorTint);glVertexAttrib4fv(4,priorFinish);
        }
    }
    void spill(WatchShape shape,Matrix4f local){
        glUniformMatrix4fv(spillAt,false,toDial.mul(local,localDial).get(values));
        glUniformMatrix4fv(spillModel,false,basis.mul(local,world).get(values));
        glBindVertexArray(shape.vao);glDrawElements(GL_TRIANGLES,shape.n,GL_UNSIGNED_INT,0L);
    }
    void part(WatchShape s,int material,int color){
        basis.mul(m,world);
        glUniformMatrix4fv(model,false,world.get(values));
        world.normal(normal);
        glUniformMatrix3fv(normalMat,false,normal.get(normals));
        int texture=white;
        if(material==4||material==6){
            texture=skin;glVertexAttrib4f(3,1.13f,.87f,.80f,0);
        }else if(material==5){
            texture=cloth;glVertexAttrib4f(3,.30f,.020f,.033f,0);
        }else if(material==1){
            texture=face;
            glVertexAttrib4f(3,1-.28f*lamp,1,1-.18f*lamp,0);
            glUniform1f(emit,.075f+.78f*lamp);
        }else if(s==band||s==body||s==rim||s==border){
            texture=s==band?strapPaint:s==body?shellPaint:s==rim?rimPaint:trimPaint;
            glVertexAttrib4f(3,1,1,1,s==band?0f:.03f);
        }else{
            float r=((color>>16)&255)/255f,g=((color>>8)&255)/255f,b=(color&255)/255f;
            glVertexAttrib4f(3,r*r,g*g,b*b,.03f);
        }
        glBindTexture(GL_TEXTURE_2D,texture);
        glBindVertexArray(s.vao);glDrawElements(GL_TRIANGLES,s.n,GL_UNSIGNED_INT,0L);
        if(material==1)glUniform1f(emit,0);
    }
    Matrix4f at(float x,float y,float z){return m.set(wrist).translate(x,y,z);}
    void close(){
        for(var s:shapes)s.close();
        glDeleteTextures(strapPaint);glDeleteTextures(shellPaint);
        glDeleteTextures(rimPaint);glDeleteTextures(trimPaint);
        glDeleteTextures(skin);glDeleteTextures(cloth);glDeleteTextures(tex);glDeleteTextures(face);glDeleteProgram(prog);
        glDeleteTextures(foreground);glDeleteFramebuffers(resolved);
        glDeleteFramebuffers(fb);glDeleteRenderbuffers(col);glDeleteRenderbuffers(depth);
    }
    static float s(double a,double b,double v){return (float)Watch.ease(a,b,v);}
    final Vector3f finger=new Vector3f(),start=new Vector3f(),vertex=new Vector3f();
    float angle,rollR,extend,startAngle,startRoll,startExtend;
    private int remembered;
    void remember(){
        start.set(finger);startAngle=angle;startRoll=rollR;startExtend=extend;
    }
    // Signed distance to the lower clip plane, in camera-space vertical units.
    float top(int mesh,float span){
        float highest=-Float.MAX_VALUE;
        float[] data=arms.data[mesh];
        for(int i=0;i<data.length;i+=12){
            m.transformPosition(data[i],data[i+1],data[i+2],vertex);
            highest=max(highest,vertex.y+span*(1-vertex.z/430));
        }
        return highest;
    }
    void updateSkin(int side){
        glBindBuffer(GL_ARRAY_BUFFER,actor[side].vbo);
        glBufferSubData(GL_ARRAY_BUFFER,0L,arms.data[side]);
        glBindBuffer(GL_ARRAY_BUFFER,0);
    }
    void pose(WatchPose w,float span){
        double t=w.elapsed,p=w.phase;
        // A short lift settles gently at eye level. When lowering, let
        // the grip loosen first and roll away before the elbow drops.
        float end=w.raising?.70f:.815f;
        float u=max(0,min(1,((float)p-.017f)/(end-.017f)));
        float rise=1-s(0,1,u),arc=(float)sin(rise*PI);
        float drop=w.raising?(1-u)*(1-u)*(1-u)*(1+3*u):rise*(1-.37f*s(.017,.755,p));
        float swing=1-(w.raising?s(.087,.635,p):s(.115,.75,p));
        float edgeOn=1-(w.raising?s(.18,.605,p):s(.24,.775,p));
        float loose=1-(w.raising?s(.275,.66,p):s(.36,.84,p));
        float pull=s(.445,.572,p);
        float reach=s(.17,.43,p),cross=s(.572,.798,p),release=s(.85,1,p);
        float breath=(float)sin(t*1.83),drift=(float)sin(t*1.21);
        if(arms.relax(loose))updateSkin(0);
        float turnAway=-1.51f*edgeOn;
        wrist.identity().translate(1-60*rise-9*arc+.65f*drift-45*swing,
                -9+breath*.74f,-91*rise-16*arc+breath*.9f-34*swing)
            .rotateZ(.192f+.009f*drift+.04f*rise-.092f*arc+.24f*swing)
            .rotateY(.072f+.019f*drift+.24f*rise+.48f*swing)
            .rotateX(.072f+.017f*breath+turnAway);
        float lower=s(.13,1,w.glance)*(1-drop);
        if(lower>0){
            wrist.m31(wrist.m31()-.435f*span*lower);
            wrist.m32(wrist.m32()-16*lower);
            wrist.rotateX(-.115f*lower);
        }
        WatchIdle idle=w.idle;
        float tilt=idle.tilt,tug=idle.tug,near=idle.near;
        if(tilt+tug+near>0){
            wrist.translate(-3*tilt-1.6f*tug+5*near,2*tilt+4*near+1.5f*tug,5*tilt+35*near)
                .rotateZ(.053f*tilt-.047f*near-.02f*tug)
                .rotateX(-.14f*tilt-.08f*near+.07f*tug)
                .rotateY(.045f*tilt-.05f*near);
        }
        if(idle.shake!=0)
            wrist.translate(-2.2f*idle.shake,1.4f*idle.shake,0)
                .rotateX(.072f*idle.shake).rotateZ(-.026f*idle.shake);
        if(drop>0){
            // Only match the clip plane at the edge of the frame. Following
            // the highest joint throughout the lift made the watch bob.
            float travel=1.30f*span+44;
            if(p<.235){
                at(34,-4,3);
                float high=top(0,span);
                at(-12,-4,3);
                float clearance=max(high,top(2,span))+4;
                travel=clearance+(travel-clearance)*s(.07,.235,p);
            }
            wrist.m31(wrist.m31()-travel*drop);
        }
        // 18 Dec, author. Share breathing and camera motion, but only the
        // left forearm rotates under the cursor. Keep the sleeve with its hand.
        hand.set(wrist);
        float space=s(0,1,w.clearance);
        if(w.clearance>0){
            float turn=s(0,.27,w.clearance);
            wrist.rotateY(w.yaw*turn).rotateX(w.pitch*turn);
        }
        float press=s(.035,.136,w.press)*(1-s(.158,.27,w.press));
        float aim=s(0,.115,w.press)*(1-s(.176,.285,w.press));
        float push=w.opening?s(.774,.834,p)*(1-s(.85,.96,p)):0;
        float edge=-18-18*pull;
        if(w.opening){
            float pass=(float)sin(PI*cross);
            // Pass below the LCD, then bring the index edge onto the lower light switch.
            float stop=KEY_EDGE-KEY_TRAVEL;
            float x=edge+cross*(28-edge)+release*8+88*(1-reach)-push*(28-stop);
            float y=-21+cross*(10+22*release)-pass*36-102*(1-reach)-release*8;
            float z=39-11*cross+pass*14+12*(1-reach)+release*8-push*4;
            // Clear the hanging left thumb before reaching for the sleeve.
            z+=68*s(.12,.29,p)*(1-s(.29,.457,p));
            finger.set(x+(stop-x)*press,y+(w.keySide()*Dial.KEY_Y-y)*aim,z+(24-z)*press);
            extend=1-release*.86f*(1-press);
            // Align with the photo in camera space. The left wrist already
            // contributes 11 degrees. Keep the back visible through contact.
            angle=-1.005f-.09f*(1-cross)-.09f*(1-reach)-.036f*w.keySide()*aim+.012f*drift*release*(1-aim);
            rollR=-.275f-.035f*(1-cross)+.018f*press;
            // The index edge approaches the lower strap from below the bezel.
            float grip=idle.strap;
            if(grip>0){
                float across=s(.34,.95,grip);
                finger.x-=across*(28+5*tug);
                finger.y-=31*s(0,.66,grip)-1.4f*tug;
                finger.z+=5*(float)sin(PI*grip)-14*s(.69,1,grip);
                extend+=(1-extend)*grip;
                angle-=.22f*grip;rollR+=.09f*grip;
            }
            if(space>0){
                // 19 Dec, author. The fingers release first. On the way back
                // lift nearer the body, then settle the index edge by the keys.
                float relax=s(0,.57,w.clearance);
                float arcOut=4*space*(1-space);
                float driftOut=w.withdrawSpeed*.55f*arcOut;
                float down=space*(.64f+.36f*space);
                finger.add(42*space+12*relax+6*driftOut,-(span+82)*down,
                           14*space+6*arcOut-3*driftOut);
                angle-=.19f*space+.10f*relax;
                rollR-=.09f*relax+.025f*driftOut;
                extend*=1-relax;
            }
            float back=s(0,1,w.returning);
            finger.lerp(start,back);
            angle+=(startAngle-angle)*back;rollR+=(startRoll-rollR)*back;extend+=(startExtend-extend)*back;
        }else{
            // Leave directly from the last rendered contact, even mid-gesture.
            float away=s(0,1,w.retreat);
            finger.set(start).add(91*away,-(span+82)*away,17*s(0,.6,w.retreat));
            angle=startAngle-.33f*away;rollR=startRoll-.07f*away;extend=startExtend*(1-away);
        }
        float x=finger.x,y=finger.y,z=finger.z;
        if(arms.index(extend,angle,rollR))updateSkin(1);
        // Keep the approaching right hand independent until it meets the cuff.
        hand.rotateX((.49f*(1-s(.18,.71,p))-turnAway)*(1-s(.33,.51,p)));
        at(34,-4,3);part(actor[0],4,0xffffff);
        hand.translate(x-arms.pad.x,y-arms.pad.y,z-arms.pad.z).mul(arms.turn);
        m.set(hand);part(actor[1],6,0xffffff);
        at(edge+6,-4,3);part(actor[2],5,0xffffff);
        m.set(hand);part(actor[3],5,0xffffff);
        caseParts(w,press,push,x);
    }

    // 21 Dec, author. Follow the actual left forearm and roll with the hand.
    float[] inspected;
    private final Vector3f along=new Vector3f(),across=new Vector3f(),back=new Vector3f();
    private void inspect(float[] a){
        along.set(a[3]-a[6],a[4]-a[7],a[5]-a[8]);
        back.set(a[9]-a[3],a[10]-a[4],a[11]-a[5]);
        back.cross(along,across);
        if(across.lengthSquared()<1e-10f)return;
        float forearm=along.length();
        if(forearm<.001f)return;
        along.normalize();across.normalize();along.cross(across,back);
        // Bite rig: the exposed wrist radius is .0179 skeleton units, with
        // 1.5 scene units per bone unit. Keep the strap on the first tenth.
        float radius=forearm*(.0179f/.137f);
        float width=radius/30.8f;
        float depth=radius/21.3f;
        basis.identity();
        wrist.identity().m00(along.x).m01(along.y).m02(along.z)
            .m10(across.x).m11(across.y).m12(across.z)
            .m20(back.x).m21(back.y).m22(back.z)
            .setTranslation(a[3],a[4],a[5]).translate(-.078f*forearm,0,0)
            .scale(width,width,depth);
        caseParts(state,0,0,0);
    }
    private void caseParts(WatchPose w,float press,float push,float x){
        at(0,0,0);part(band,3,0x353e45);
        part(body,3,0x435762);
        for(int side=-1;side<=1;side+=2){
            at(0,side*20.1f,28);part(lug,3,0x192329);
        }
        at(0,0,28.25f);part(border,3,0xb4a681);
        at(0,0,29);part(rim,3,0x202c34);
        at(0,0,30.1f);part(glass,1,0xffffff);
        for(int button=-1;button<=1;button+=2){
            // The smaller cap starts moving only when the index edge lands.
            boolean touching=(button==w.keySide()&&press>0)||(button==-1&&push>0);
            float depression=touching?max(0,min(KEY_TRAVEL,KEY_EDGE-x)):0;
            float center=KEY_EDGE-KEY_WIDTH*.5f-depression;
            at(center,button*Dial.KEY_Y,Dial.KEY_Z);part(key,3,button==1?0xd06c30:0x979b8e);
        }
    }
}
