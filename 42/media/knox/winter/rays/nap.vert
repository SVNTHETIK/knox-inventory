#version 330 core
layout(location=0) in vec3 aVertex;
layout(location=1) in vec4 aRoot;
uniform samplerBuffer uToy;
uniform mat4 uViewProj,uModel;
uniform mat3 uNormalMat;
uniform vec3 uEye,uWick;
uniform vec2 uSize;
uniform float uDensity,uLight;
out vec2 vStroke;
flat out vec2 vUv;
flat out vec3 vEnergy;
flat out float vOpacity;
vec4 vertices(int k){
    return texelFetch(uToy,int(aVertex.x)*3+k)*aRoot.x+
           texelFetch(uToy,int(aVertex.y)*3+k)*aRoot.y+
           texelFetch(uToy,int(aVertex.z)*3+k)*aRoot.z;
}
void main(){
    vec4 pos=vertices(0),uv=vertices(1);
    vec3 n=normalize(uNormalMat*vec3(pos.w,uv.xy));
    vec3 root=(uModel*vec4(pos.xyz,1.)).xyz;
    vec3 v=normalize(uEye-root);
    vUv=uv.zw;
    float seed=aRoot.w;
    float along=float(gl_VertexID>>1);
    float side=float(gl_VertexID&1)*2.-1.;
    float nv=dot(n,v);
    float grazing=1.-clamp(abs(nv),0.,1.);
    float strand=fract(143.08*seed);
    vec3 tip=normalize(vec3(pos.w,uv.xy)+vec3(.44*cos(seed*60.),-.32+.34*strand,.29*sin(seed*76.)));
    vec3 axis=normalize(uNormalMat*tip);
    float hair=mix(.00077,.00236,seed*seed);
    vec4 foot=uViewProj*vec4(root,1.);
    vec4 end=uViewProj*vec4(root+axis*hair,1.);
    vec2 len=(end.xy/end.w-foot.xy/foot.w)*uSize;
    vec2 perp=normalize(vec2(-len.y,len.x)+vec2(1.e-6));
    gl_Position=mix(foot,end,along);
    float width=clamp(.00018*uDensity,1.,2.31);
    gl_Position.xy+=perp*gl_Position.w*side*width*(1.-.56*along)/uSize;
    vStroke=vec2(side,along);
    vec3 sky=normalize(vec3(.82,2.32,-8.)-root*1.22);
    vec3 lamp=normalize(uWick-root*1.22);
    float cold=.24+.76*max(0.,dot(axis,sky));
    float warm=.23+.77*max(0.,dot(axis,lamp));
    float back=.43+.57*max(0.,dot(sky,-v));
    vEnergy=vec3(.131,.202,.297)*cold*back+vec3(.168,.092,.043)*warm*uLight;
    vEnergy*=.65+.65*strand;
    vOpacity=smoothstep(345.,990.,uDensity)*smoothstep(-.21,.04,nv)*(.19+.58*grazing*grazing);
}
