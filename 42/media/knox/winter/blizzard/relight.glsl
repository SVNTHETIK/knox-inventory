// Updated in bands. Shares the exact wire loop including shadow filtering,
// and reads the real material (including normal perturbations).
void main(){
    vec4 tex=vFinish>=20?vec4(1.):texture(uTexture,vUv);
    if(tex.a<.5)discard;
    vec3 albedo=tex.rgb*vTint.rgb;
    vec3 view=unit(uEye-vWorld);
    vec3 normal=unit(vNormal);
    if(dot(normal,view)<0.)normal=-normal;
    vec3 metres=vWorld*1.22;
    /* TABLE */
    float footprint=max(length(dFdx(metres)),length(dFdy(metres)));
    Surface finish=finishOf(metres,normal,albedo,view);
    relief(finish,albedo,metres,normal,view,footprint);
    vec4 wear=finishIV(finish,albedo,metres,normal,view,footprint);
    fittings5(finish,albedo,metres,normal,footprint,wear);
    deposit6(finish,albedo,metres,normal,footprint);
    vec3 n=finish.n;
    bool chimney=false,materials=true;
    vec3 light=vec3(0.),shine=vec3(0.);
    int start=1,stop=uCount;
/* LIGHT_LOOP */
    illuminance6=vec4(light,1./gl_FragCoord.w);
    specular6=vec4(shine,group6(normal));
}
