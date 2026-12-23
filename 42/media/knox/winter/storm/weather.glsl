// Same outside clock and gust as the snow streaks. All samples along a ray from
// the far wall see the same drifting band. Its width is in metres, not pixels.
uniform vec4 uWeather; // seconds, gust, use wind, accumulated wind
float snowSheet(vec2 wall) {
    float x=wall.x-.46*wall.y-.56*uWeather.x-.94*uWeather.w;
    float bend=.28*sin(wall.y*.94-uWeather.x*.48+x*.78);
    float banks=.52*sin(x*1.03+bend)+.28*sin(x*1.67+.75*wall.y-.33*uWeather.w)
             +.20*sin(x*2.83-bend*2.+wall.y*.74);
    return smoothstep(-.63,.88,banks+.73*uWeather.y);
}
float shaftPower(vec3 point){
    if(uWeather.z<.5)return 1.;
    vec2 aperture=point.xy-vec2(.17,-.42)*(point.z+8.);
    float veil=snowSheet(aperture);
    return mix(1.23,.59-.27*uWeather.y,veil);
}
vec3 outdoorVeil(vec3 p){
    if(uWeather.z<.5)return vec3(1.);
    float depth=max(0.,-8.-p.z);
    float cloud=snowSheet(p.xy/(1.+.17*depth));
    return mix(vec3(.94,.986,1.05),vec3(1.16,1.19,1.23),cloud*(.57+.43*uWeather.y));
}
