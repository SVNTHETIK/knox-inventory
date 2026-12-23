#version 330 core
// The existing garland drives a small defocused highlight only when the bulb
// is visible. A bulb does not project onto a foreground face or a toy.
uniform mat4 uViewProj;
uniform vec3 uBulb[30],uBulbCol[30];
uniform sampler2D uDepth,uFocus;
uniform vec2 uTexel;
uniform float uShown,uPower,uAperture,uMaxBlur,uTol;
out vec3 vEnergy;
out vec2 vDisc;
flat out float vDepth;
void main(){
    int lamp=gl_VertexID/6;
    int corner=gl_VertexID%6;
    vec2 k=vec2(corner==1||corner==2||corner==4?1.:-1.,corner==0||corner==1||corner==3?-1.:1.);
    vec4 origin=uViewProj*vec4(uBulb[lamp],1.);
    vec2 uv=origin.xy/max(.01,origin.w)*.5+.5;
    float focus=1./max(.005,textureLod(uFocus,vec2(.5),0.).r);
    float off=abs(1.-focus/max(.1,origin.w));
    float extent=uPower*min(uMaxBlur,uAperture*max(0.,off-uTol));
    float sceneZ=20./(200.-199.9*textureLod(uDepth,uv,0.).x);
    if(origin.w<.1||extent<.59||sceneZ+.092<origin.w||any(lessThan(uv,vec2(0.)))||any(greaterThan(uv,vec2(1.)))){
        gl_Position=vec4(3.,3.,3.,1.);
        return;
    }
    vec2 radial=(uv-.5)*vec2(uTexel.y/uTexel.x,1.);
    vec2 axis=normalize(radial+vec2(.001,.0005));
    float factor=1.-.33*min(.86,dot(radial,radial));
    float radius=extent*1.25+.81;
    vec2 shift=axis*k.x*factor+vec2(-axis.y,axis.x)*k.y;
    gl_Position=origin+vec4(shift*radius*2.*uTexel*origin.w,0.,0.);
    vDisc=k;
    vEnergy=uBulbCol[lamp]*uShown*smoothstep(.57,3.8,extent)*min(.18,.025+1.58/origin.w);
    vDepth=origin.w;
}
