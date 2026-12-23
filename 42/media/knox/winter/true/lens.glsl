// Offset aperture samples in concentric discs. Foreground boundaries cannot
// borrow a distant glow. The same aperture is used at rest from frame to frame.
uniform sampler2D uHalf4,uQuarter4;
uniform int uWalk4;
void main(){
    float focus=1./max(textureLod(uFocus,vec2(.5),0.).r,1./uFar);
    float z=linearDepth(textureLod(uDepth,vUv,0.).x);
    float blur=blurOf(z,focus);
    vec3 center=textureLod(uPicture,vUv,0.).rgb;
    float radius=uPower*uMaxBlur;
    if(radius<.44){fragColor=vec4(center,1.);return;}
    vec2 off=(vUv-.5)*vec2(1.4,1.);
    float edge=clamp(length(off),.0,.95);
    vec2 hor=normalize(off+.00001),ver=vec2(-hor.y,hor.x);
    vec3 sum=center*center;
    float total=1.;
    int taps=uWalk4==1?24:36;
    vec2 dir=vec2(.83147,.55557);
    bool soft=blur>3.1;
    if(soft){
        vec2 step4=3.78*uTexel;
        vec4 neighbours=vec4(textureLod(uDepth,vUv+step4,0.).x,textureLod(uDepth,vUv-step4,0.).x,
            textureLod(uDepth,vUv+vec2(-step4.x,step4.y),0.).x,textureLod(uDepth,vUv+vec2(step4.x,-step4.y),0.).x);
        float closest=linearDepth(min(min(neighbours.x,neighbours.y),min(neighbours.z,neighbours.w)));
        if(closest<z*.86)soft=false;
    }
    mat2 rot=mat2(-.73736887,.67549029,-.67549029,-.73736887);
    for(int k=0;k<taps;k++){
        dir=rot*dir;
        float fraction=sqrt((float(k)+.53)/float(taps));
        float r=fraction*radius;
        vec2 disc=dir.x*hor*(1.-.23*edge*edge)+dir.y*ver;
        vec2 st=vUv+disc*r*uTexel;
        float depth=linearDepth(textureLod(uDepth,st,0.).x);
        float reach=blurOf(depth,focus);
        if(depth>=z)reach=min(reach,blur);
        float w=clamp(reach-r+1.,0.,1.);
        if(w<=.001)continue;
        vec3 light;
        if(!soft||depth<z*.84){
            vec3 colour=textureLod(uPicture,st,0.).rgb;
            light=colour*colour;
        }else{
            light=textureLod(uHalf4,st,0.).rgb;
            if(blur>6.1)light=mix(light,textureLod(uQuarter4,st,0.).rgb,.78*smoothstep(6.1,14.,blur));
        }
        float l=max(light.r,max(light.g,light.b));
        float kLight=smoothstep(.31,1.,l)*min(1.,r*.49);
        float rim=smoothstep(.63,.99,fraction);
        w*=1.+kLight*(.86+.44*rim);
        sum+=w*light;
        total+=w;
    }
    fragColor=vec4(sqrt(sum/max(1.,total)),1.);
}
