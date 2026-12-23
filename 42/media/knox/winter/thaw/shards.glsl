// These are individual pieces still caught at the top of the right-hand window.
uniform float uHoar6;
vec4 rim6(vec4 pane,vec3 p){
    if(p.z> -7.76||uHoar6<.001)return pane;
    float h=max(.0,2.50-p.y);
    float spot=iceNoise(floor(p.xy*17.));
    float dust=iceNoise(floor(p.xy*118.));
    float damp=.5+.24*sin(p.x*21.23)+.19*sin(p.x*13.85+.61)+.061*spot+.12*dust;
    float f=uHoar6*smoothstep(.31,.83,damp)*(1.-smoothstep(.001,.018+.071*damp,h+.012*dust));
    vec3 rime=.61*sky5.rgb+.44*horizon5.rgb+.21*beam5.rgb;
    return mix(pane,vec4(rime,.94),min(.81,f*(.59+.42*dust)));
}
