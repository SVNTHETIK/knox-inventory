#version 330 core
// Paper-thin ice discs. Stretch the point spread along projected travel
// and rotate the individual crystals about a second, independent axis.
layout(location=0) in vec4 aCentre;
layout(location=1) in vec4 aDrift;
layout(location=2) in vec4 aType;
uniform mat4 uViewProj;
uniform vec2 uScreen;
uniform float uProjY;
out vec2 vAt;
flat out vec4 vForm;
flat out vec4 vSeed;
#ifdef VELOCITY
uniform mat4 uHistory;
uniform float uStep;
uniform vec2 uShift;
out vec2 vVelocity;
#else
uniform mat4 uLightViewProj;
uniform sampler2D uShadow,uPointMap;
uniform int uCount;
uniform vec4 uAt[25];
uniform vec3 uTint[25];
flat out vec3 vColour;
/* TILE */

vec3 lighting(vec3 m,vec3 p,float glitter,float radius,bool haze){
    vec3 s=(uLightViewProj*vec4(p,1.)).xyz*.5+.5;
    float sky=step(s.z-.00073,textureLod(uShadow,s.xy,0.).x);
    float gap=max(0.,1.0-(m.z+8.)*.09);
    float skywrap=.105+gap*gap*(.75+.21*sky);
    // Forward scattering along the holes in the wall and diffuse return
    // from the snow outside. At twilight most of the incident blue light
    // is scattered back into the room, even without a direct solar beam.
    float white=clamp(sqrt(dot(sky5.rgb,vec3(.34,.52,.33)))*1.41,.105,1.14);
    vec3 source=mix(sky5.rgb,vec3(.74,.87,1.08)*white,.71)+horizon5.rgb*.11;
    vec3 colour=source*(.057+skywrap*1.03);
    colour+=beam5.rgb*sky*(.46+.33*glitter);
    for(int i=0;i<uCount;i++){
        vec3 delta=m-uAt[i].xyz;
        float d2=dot(delta,delta);
        if(d2>(i==0?13.5:4.26)) continue;
        float visibility=lineOfSight(m,i);
        float flux=i==0?.79:.24;
        float cone=.13+.87*visibility;
        float falloff=max(0.,1.-d2*(i==0?.074:.23));
        colour+=uTint[i]*(cone*falloff*flux/(d2+.19));
    }
    return colour*(haze?.89:1.21+glitter*.69);
}
#endif
// World-space plate. A loose clump has a second, smaller lobe on a
// different plane. A crystal at rest lies flat on its supporting surface.
vec3 plate6(vec2 uv,float angle,float seed,bool lobe,bool settled){
    float turn=angle*.66+seed*.81;
    float tilt=settled?0.:1.15+.91*sin(angle*.79+seed*3.1)+(lobe?1.52:0.);
    vec3 along=vec3(cos(turn),0.,sin(turn));
    vec3 across=vec3(-along.z*cos(tilt),sin(tilt),along.x*cos(tilt));
    if(lobe)uv=uv*.76+vec2(.18,-.045);
    return along*uv.x+across*uv.y;
}
void main(){
    vec3 p=aCentre.xyz/1.22;
    float radius=aCentre.w/1.22;
    int type=int(aType.z+.5);
    bool haze=type==3||type==4;
    vec4 clip=uViewProj*vec4(p,1.);
    float d=max(.06,clip.w);
    float alpha=aDrift.w*smoothstep(haze?.36:.18,haze?1.26:.61,d);
    float pixel=radius*(uScreen.y*.5*uProjY)/d;
    float minPixel=clamp(.00149*uScreen.y,.98,2.4);
    alpha*=min(1.,pixel/minPixel+.13);
    float w=max(pixel,minPixel);
    float c=cos(aType.x),s=sin(aType.x);
    vec4 velocity=uViewProj*vec4(aDrift.xyz/1.22,0.);
    vec2 flow=(velocity.xy-clip.xy*(velocity.w/d))*(.5*uScreen/d);
    float speed=length(flow);
    float motion=haze?0.:min(w*1.65,.0021*speed);
    vec2 axis=(speed<.5||haze)?vec2(c,s):flow/speed;
    vec2 right=vec2(-axis.y,axis.x);
    bool lobe=gl_VertexID>=4;
    vec2 coords=vec2((gl_VertexID&1)==0?-1.:1.,(gl_VertexID&2)==0?-1.:1.);
    float incline=.76+.24*sin(aType.y*4.+aType.x*.88);
    if(type==7)incline=.52;
    if(type==3)incline=.42;
    if(type==4)incline=.79;
    vec2 delta=(w+motion)*coords.x*axis+w*incline*coords.y*right;
    float detail=haze||type==6?0.:smoothstep(1.47,4.76,pixel);
    vec4 projected=vec4(clip.xy+delta*(2.*clip.w/uScreen),clip.zw);
    // At the transition keep a common silhouette. The small snow and
    // vapour stay soft. No camera-facing plate at arm's length.
    if(detail>0.){
        vec3 offset=plate6(coords,aType.x,aType.y,lobe,type==7);
        vec4 tumbling=clip+uViewProj*vec4(offset*radius,0.);
        tumbling.xy+=axis*(motion*coords.x*.48)*(2.*d/uScreen);
        projected=mix(projected,tumbling,detail);
    }
    if(lobe)alpha*=smoothstep(3.1,7.36,pixel)*.73;
    vAt=coords;
    vForm=vec4(c,s,pixel,alpha);
    vSeed=vec4(aType.y,aType.z,aType.w,clip.w);
    gl_Position=projected;
    if(clip.w<=.085||alpha<.004)gl_Position=vec4(2.,2.,2.,1.);
#ifdef VELOCITY
    if(haze||alpha<.16)gl_Position=vec4(2.,2.,2.,1.);
    vec4 old=uHistory*vec4(p-aDrift.xyz*(uStep/1.22),1.);
    vec4 now=clip;
    if(detail>0.){
        vec3 offset=plate6(coords,aType.x-uStep*aType.w,aType.y,lobe,type==7);
        old+=uHistory*vec4(offset*(radius*detail),0.);
        now+=uViewProj*vec4(plate6(coords,aType.x,aType.y,lobe,type==7)*(radius*detail),0.);
    }
    vVelocity=old.w<.001?vec2(0.):clamp(.5*(old.xy/old.w-now.xy/max(.06,now.w))+uShift/uScreen,-1.,1.);
#else
    float sparkle=pow(max(.00001,.5+.5*sin(aType.x+aType.y*5.)),12.);
    vColour=lighting(aCentre.xyz,p,sparkle,radius,haze)*(lobe?.83:1.);
#endif
}
