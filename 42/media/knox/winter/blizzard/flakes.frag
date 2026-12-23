#version 330 core
in vec2 vAt;
flat in vec4 vForm;
flat in vec4 vSeed;
#ifdef VELOCITY
layout(location=0) out float clipDepth;
layout(location=1) out vec2 velocity;
in vec2 vVelocity;
uniform bool uCut;
#else
uniform sampler2D uScene,uGrain;
uniform vec2 uRange;
flat in vec3 vColour;
out vec4 fragColor;
#endif

float crystal(vec2 st,float radius,int kind){
    vec2 p=mat2(vForm.x,vForm.y,-vForm.y,vForm.x)*st;
    float soft=clamp(1.11/max(.25,vForm.z),.075,.74);
    float mixFactor=smoothstep(1.31,4.35,vForm.z);
    float simple=1.-smoothstep(.08,1.02,radius);
    if(mixFactor<=0.)return simple;
    float phase=vSeed.x;
    float angle=atan(p.y,p.x+.00001);
    float edge=.61+.116*cos(3.*angle+phase)+.089*sin(5.*angle-phase)+.06*cos(8.*angle);
    float a=1.-smoothstep(edge-soft,edge+soft,radius);
    if(kind==1){
        // Fold six arms, each bearing paired, short side branches.
        float phi=abs(mod(angle+.523599,1.047198)-.523599);
        vec2 f=radius*vec2(cos(phi),sin(phi));
        float stem=max(f.y-.047,f.x-.92);
        float twig=abs(f.x-f.y*.68-.42)-.042;
        twig=min(twig,abs(f.x-f.y*.67-.66)-.04);
        float pattern=min(stem,max(twig,f.y-.196));
        float frost=1.-smoothstep(-soft*.44,soft*.72,pattern);
        a=max(a*.39,frost);
    }
    if(kind==2||kind==5){
        float twin=length(p+vec2(.34,-.22));
        a=max(a,1.-smoothstep(.256-soft,.256+soft,twin));
    }
    return mix(simple,a,mixFactor);
}
void main(){
    float d2=dot(vAt,vAt);
    if(d2>=1.)discard;
    int type=int(vSeed.y+.5);
    float a=vForm.w;
#ifdef VELOCITY
    if(a*crystal(vAt,sqrt(d2),type)<.38)discard;
    velocity=uCut?vec2(0.):vVelocity;
    clipDepth=gl_FragCoord.z;
#else
    bool cloud=type==3||type==4;
    float scene=texelFetch(uScene,ivec2(gl_FragCoord.xy),0).r;
    float gap=(uRange.x*uRange.y)/(uRange.y-scene*(uRange.y-uRange.x))-1./gl_FragCoord.w;
    if(gap<0.)discard;
    vec3 tint=vColour;
    if(cloud){
        vec2 q=vAt*vec2(.69,.49)+vSeed.xx*.77+vSeed.z*vec2(.26,.12);
        float low=texture(uGrain,q*.125).r;
        float high=texture(uGrain,q*.41).r;
        float billow=clamp(.33+low*.92+high*.44,0.,1.48);
        a*=smoothstep(0.,.236,gap)*(1.-d2)*(1.-d2)*billow;
    }else{
        a*=crystal(vAt,sqrt(d2),type)*smoothstep(0.,type==7?.001:.012,gap);
        tint*=1.-.145*dot(vAt,vForm.xy);
        if(vForm.z>3.){
            vec2 grain=vAt*vec2(.022,.032)+vSeed.xx*.67;
            float relief=textureLod(uGrain,grain,0.).x-.5;
            float size=smoothstep(3.,21.,vForm.z);
            tint*=1.+size*(relief*.37-.18*d2);
            a*=1.-size*(.115+.28*relief);
        }
    }
    fragColor=vec4(tint,a);
#endif
}
