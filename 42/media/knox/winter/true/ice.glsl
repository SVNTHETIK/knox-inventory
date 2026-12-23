// Rime on the surviving panes. Thin branching grains grow in from the frame.
float iceNoise(vec2 p){
    vec3 q=fract(p.xyx*vec3(.1027,.1144,.1639));
    q+=dot(q,q.yzx+31.25);
    return fract((q.x+q.y)*q.z);
}
vec4 iceIV(vec4 pane,vec3 p,vec3 n,vec3 view){
    vec2 tex=p.xy;
    float sill=min(abs(tex.x+1.41),abs(tex.x-1.48));
    float edge=max(smoothstep(.48,.91,sill),1.-smoothstep(.0,.52,abs(tex.y-1.02)));
    vec2 st=tex*vec2(16.2,17.4);
    st.x+=.28*sin(3.*st.y);
    float seed=iceNoise(floor(st));
    vec2 pt=fract(st)-.5;
    float a=atan(pt.x,pt.y)+seed*6.;
    float branch=pow(max(0.,cos(6.*a+sin(28.*length(pt))*.27)),12.);
    float spike=exp(-length(pt)*3.3)*branch;
    float thin=(.048+.173*seed+.43*spike)*(.29+.71*edge);
    float glint=pow(1.-clamp(abs(dot(n,view)),0.,1.),3.);
    vec3 glaze=vec3(.336,.504,.656)*(.69+glint+spike*.56);
    return vec4(mix(pane.rgb,glaze,thin),min(.922,pane.a+thin*.36));
}
