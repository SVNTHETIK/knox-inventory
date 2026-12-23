package knox.java;

import static org.lwjgl.opengl.GL43.*;

/** Independent menu-only midpoint synthesis. Motion is current to previous
 * in bottom-up normalized coordinates. Never interpolate menu text or input. */
final class WinterUpscale {
    static int texture(int w,int h,int format){
        int saved=glGetInteger(GL_TEXTURE_BINDING_2D);
        int tex=glGenTextures();
        glBindTexture(GL_TEXTURE_2D,tex);
        glTexStorage2D(GL_TEXTURE_2D,1,format,w,h);
        glBindTexture(GL_TEXTURE_2D,saved);
        Neural.sampleable(tex);
        return tex;
    }
    private static final String KERNEL="""
        #version 430 core
        layout(local_size_x=8,local_size_y=8) in;
        layout(binding=0) uniform sampler2D past;
        layout(binding=1) uniform sampler2D current;
        layout(binding=2) uniform sampler2D motion;
        layout(binding=3) uniform sampler2D depth;
        layout(binding=4) uniform sampler2D oldDepth;
        layout(binding=0,rgba8) writeonly uniform image2D target;
        uniform vec2 shift;
        uniform vec2 lastShift;
        void main(){
            ivec2 id=ivec2(gl_GlobalInvocationID.xy);
            vec2 size=vec2(imageSize(target));
            if(any(greaterThanEqual(id,imageSize(target))))return;
            vec2 uv=(vec2(id)+.5)/size;
            // Invert the backward motion field at half time. Correct once
            // for perspective and reject unreliable vectors on silhouettes.
            vec2 v=textureLod(motion,uv+shift,0.).xy;
            vec2 u=uv-.5*v;
            vec2 v2=textureLod(motion,u+shift,0.).xy;
            vec2 a=uv-.5*v2, b=uv+.5*v2;
            float z=textureLod(depth,a+shift,0.).r;
            float old=textureLod(oldDepth,b+lastShift,0.).r;
            float error=abs(old-z)/max(1.e-5,1.-min(old,z));
            float reject=max(smoothstep(.04,.23,error),smoothstep(.75,5.,length((v-v2)*size)));
            if(any(greaterThan(abs(b-.5),vec2(.5))))reject=1.;
            vec4 before=textureLod(past,b,0.);
            vec4 after=textureLod(current,a,0.);
            vec4 colour=mix(before,after,.5);
            imageStore(target,id,mix(colour,texelFetch(current,id,0),reject));
        }
        """;
    static final class Generation implements Neural.Generator {
        private int program,previous,priorZ,output,shift,last;
        private float dx,dy;
        private final int[] textures=new int[5],samplers=new int[5];
        public void prepare(){}
        public int factor(){return 2;}
        public int maximum(){return 2;}
        public int generated(int index){return output;}
        public void open(Neural.Request r){
            if(r.factor()!=2)throw new IllegalArgumentException("Knox FG x2");
            int shader=glCreateShader(GL_COMPUTE_SHADER);
            try{
                glShaderSource(shader,KERNEL);
                glCompileShader(shader);
                if(glGetShaderi(shader,GL_COMPILE_STATUS)==0)throw new IllegalStateException(glGetShaderInfoLog(shader));
                program=glCreateProgram();
                glAttachShader(program,shader);
                glLinkProgram(program);
                if(glGetProgrami(program,GL_LINK_STATUS)==0)throw new IllegalStateException(glGetProgramInfoLog(program));
            }finally{glDeleteShader(shader);}
            shift=glGetUniformLocation(program,"shift");
            last=glGetUniformLocation(program,"lastShift");
            previous=texture(r.w(),r.h(),GL_RGBA8);
            output=texture(r.w(),r.h(),GL_RGBA8);
            priorZ=texture(r.inputW(),r.inputH(),GL_R32F);
            int old=glGetInteger(GL_TEXTURE_BINDING_2D);
            glBindTexture(GL_TEXTURE_2D,priorZ);
            glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MAG_FILTER,GL_NEAREST);
            glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MIN_FILTER,GL_NEAREST);
            glBindTexture(GL_TEXTURE_2D,old);
        }
        public void generate(Neural n,int scene,int z,int velocity,boolean reset){
            float x=n.offsetX/n.iw,y=n.offsetY/n.ih;
            if(!reset){
                int prog=glGetInteger(GL_CURRENT_PROGRAM),active=glGetInteger(GL_ACTIVE_TEXTURE);
                int image=glGetIntegeri(GL_IMAGE_BINDING_NAME,0),level=glGetIntegeri(GL_IMAGE_BINDING_LEVEL,0);
                int layer=glGetIntegeri(GL_IMAGE_BINDING_LAYER,0),access=glGetIntegeri(GL_IMAGE_BINDING_ACCESS,0);
                boolean layered=glGetIntegeri(GL_IMAGE_BINDING_LAYERED,0)!=0;
                int format=glGetIntegeri(GL_IMAGE_BINDING_FORMAT,0);
                for(int i=0;i<5;i++){
                    glActiveTexture(GL_TEXTURE0+i);
                    textures[i]=glGetInteger(GL_TEXTURE_BINDING_2D);
                    samplers[i]=glGetInteger(GL_SAMPLER_BINDING);
                    glBindSampler(i,0);
                    glBindTexture(GL_TEXTURE_2D,i==0?previous:i==1?scene:i==2?velocity:i==3?z:priorZ);
                }
                try{
                    glUseProgram(program);
                    glUniform2f(shift,x,y);glUniform2f(last,dx,dy);
                    glBindImageTexture(0,output,0,false,0,GL_WRITE_ONLY,GL_RGBA8);
                    glDispatchCompute((n.ow+7)/8,(n.oh+7)/8,1);
                    glMemoryBarrier(GL_FRAMEBUFFER_BARRIER_BIT|GL_TEXTURE_FETCH_BARRIER_BIT|GL_SHADER_IMAGE_ACCESS_BARRIER_BIT);
                }finally{
                    glBindImageTexture(0,image,level,layered,layer,access,format);
                    for(int i=0;i<5;i++){
                        glActiveTexture(GL_TEXTURE0+i);glBindTexture(GL_TEXTURE_2D,textures[i]);glBindSampler(i,samplers[i]);
                    }
                    glActiveTexture(active);glUseProgram(prog);
                }
            }
            Neural.copy(scene,previous,n.ow,n.oh);
            Neural.copy(z,priorZ,n.iw,n.ih);
            dx=x;dy=y;
        }
        public void close(){
            glDeleteTextures(previous);glDeleteTextures(output);glDeleteTextures(priorZ);
            if(program!=0)glDeleteProgram(program);
        }
    }
}
