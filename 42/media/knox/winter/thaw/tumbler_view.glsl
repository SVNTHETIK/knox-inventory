// Counter glass only. Filter the opaque scene before the lens focuses on the cup.
vec3 tumblerView(vec2 uv,vec2 px,float depth,float thick){
    float radius=clamp(.0048/(px.y*max(.15,depth))*(1.+.38*thick),1.2,17.);
    vec2 d=vec2(1.,0.);
    vec3 sum=vec3(0.);
    for(int i=0;i<32;i++){
        float t=(float(i)+.5)/32.;
        vec2 tap=uv+px*d*radius*sqrt(t);
        sum+=textureLod(uTexture,clamp(tap,px,1.-px),0.).rgb*(1.-.84*t);
        d=mat2(-.73737,.67549,-.67549,-.73737)*d;
    }
    return sum/18.56;
}
// Broken, tapered strokes anchored to the facets in bar coordinates.
float cupStroke(vec2 q){
    vec2 cell=floor(q);
    vec3 h=fract(cell.xyx*vec3(.1031,.1030,.0973));
    h+=dot(h,h.yzx+33.33);
    vec2 seed=fract((h.xx+h.yz)*h.zy);
    vec2 a=fract(q)-.5;
    a.x+=.24*(seed.x-.5)+.28*a.y*(seed.y-.5);
    a.y=(a.y+.19*(seed.y-.5))*(1.18+.86*seed.x);
    float taper=.065+.19*seed.y-.47*abs(a.y+.06);
    return smoothstep(-.035,.035,taper-abs(a.x))*(1.-smoothstep(.34,.45,abs(a.y)))*step(.39,seed.x);
}
