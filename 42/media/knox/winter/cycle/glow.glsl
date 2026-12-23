// Read the actual filament pixels before the film compresses them. MSAA
// coverage is part of the integral. No additive sprites behind foreground props.
#ifdef SINGLE5
uniform sampler2D uRadiant;
#else
uniform sampler2DMS uRadiant;
#endif
uniform int uNs;
uniform vec2 uImage,uSub;
vec3 hot5(ivec2 p){
    vec3 outLight=vec3(0.);
    p=clamp(p,ivec2(0),ivec2(uImage)-1);
    for(int i=0;i<uNs;i++){
#ifdef SINGLE5
        vec4 h=texelFetch(uRadiant,p,0);
#else
        vec4 h=texelFetch(uRadiant,p,i);
#endif
        if(abs(h.a-15./128.)>.001)continue;
        float peak=max(h.r,max(h.g,h.b));
        vec3 hue=max(h.rgb-.027,vec3(0.));
        hue/=max(peak,.1);
        // Keep some of the spectral colour of an old lacquered glass bulb,
        // even at the white-hot bend of its tungsten filament.
        outLight+=hue*(.72+.28*hue)*smoothstep(.20,1.93,peak)*(2.6+min(peak,6.)*.56);
    }
    return outLight/float(uNs);
}
vec3 exposed5(){
    vec2 p=vUv*uImage+uSub-.5;
    ivec2 at=ivec2(floor(p));
    vec2 f=fract(p);
    return mix(mix(hot5(at),hot5(at+ivec2(1,0)),f.x),
               mix(hot5(at+ivec2(0,1)),hot5(at+ivec2(1,1)),f.x),f.y);
}
