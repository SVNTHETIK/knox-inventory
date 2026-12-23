vec2 acrossIV(vec3 eye4,vec3 ray,float z){
    return eye4.xy+ray.xy*((z-eye4.z)/min(-.046,ray.z));
}
float cloudIV(vec2 pos,float rate){
    vec2 p=pos*vec2(.43,1.3)+vec2(-.82*uWeather.w-.59*uWeather.x,.285*uWeather.x)*rate;
    return .59*field4(p)+.31*field4(p*1.83+3.46)+.1*field4(p*4.68);
}
vec3 bankIV(vec3 eye4,vec3 ray,vec3 behind,float depth){
    if(ray.z>-.046||eye4.z< -17.9)return behind;
    vec2 middle=acrossIV(eye4,ray,-13.6);
    float clear=clarityIV();
    float line=snowSheet(middle*.64);
    float plume=cloudIV(middle,1.13);
    float mist=smoothstep(.16,.83,.49*plume+.32*line+.19*uWeather.y);
    float fade=smoothstep(8.41,19.1,depth);
    vec3 white=vec3(.439,.551,.644)*(.927+.097*line+.11*plume);
    float farMix=clamp(.17+.71*mist-.137*clear,.0,1.)*fade;
    vec3 base=mix(behind,white,farMix);
    // Legacy haze. VI removes this block by its opening line in noCard().
    if(depth>18.35){
        base=mix(base,white,.14*smoothstep(18.35,38.,depth));
    }
    return base;
}
