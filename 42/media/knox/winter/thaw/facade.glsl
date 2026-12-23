// Winter clearing. Branch tints include canopy occlusion, with soft
// blue skylight on the snow and less contrast behind the first stand.
flat in int vFinish;
void main(){
    vec4 diffuse=texture(uTexture,vUv);
    if(diffuse.a<.5)discard;
    vec3 surface=diffuse.rgb*vTint.rgb;
    vec3 n=normalize(vNormal);
    vec3 p=vWorld*1.22;
    vec3 view=normalize(p-uEye*1.22);
    float d=max(.0,-p.z-8.);
    float sun=max(.0,dot(n,axis5.xyz));
    float high=clamp(.42+.51*n.y,.12,.97);
    float snow=step(.5,vTint.w)*smoothstep(.19,.62,diffuse.b);
    float lower=smoothstep(.19,1.3,p.y);
    float twig=float(vTint.w>.5&&vTint.w<1.5);
    float scatter=max(.0,dot(view,axis5.xyz));
    vec3 color=surface*(sky5.rgb*(high+.08+twig*.072)+beam5.rgb*(.67*sun+.08));
    color+=surface*beam5.rgb*(twig*.29*scatter+snow*.2);
    color*=mix(.48,1.,lower);
    color+=sky5.rgb*snow*(.044+.092*high)*mix(.56,1.,lower);
    float gust=sin(.47*p.x+.8*p.z+.84*p.y-1.42*seconds5+.6*sin(.61*p.y+seconds5));
    // Match the original snowfield at the overlap, independently of bark.
    if(vTint.w>1.5){
        float drift=.96+.035*sin(p.x*1.1+p.z*.8)+.02*sin(p.z*2.7-p.x*.71);
        color=drift*(sky5.rgb*(.43+.19*n.y)+beam5.rgb*(.06+.34*sun));
    }
    float veil=.005*d+.017*max(0.,d-17.)+.031*max(0.,d-29.);
    float opacity=1.-exp2(-veil-d*storm5*(.098+.015*gust));
    vec3 fog=mix(sky5.rgb,horizon5.rgb,.22+.6*pow(scatter,4.))*(.5+.24*storm5);
    fragColor=vec4(mix(color,fog,opacity),.25);
}
