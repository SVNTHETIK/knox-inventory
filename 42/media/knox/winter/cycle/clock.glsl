// Winter V. Shared by direct light, world-space transport, surfaces and film.
layout(std140) uniform WinterClock {
    vec4 sun5,moon5,sky5,beam5,zenith5,horizon5,axis5,power5;
    vec4 mount5[90];
};
#define hours5 power5.z
#define day5 sun5.w
#define dusk5 sky5.w
#define haze5 zenith5.w
#define storm5 horizon5.w
#define clear5 beam5.a
#define filament5 power5.x
// power5.w is the wall switch program. Only the xyz components of a mount
// are used by the glass intersection, leaving space for the common dye.
vec3 wireDye5(){return vec3(mount5[0].w,mount5[1].w,mount5[2].w);}
vec3 wireReturn5(vec3 warm){
    return power5.w<4.5 ? warm : warm.r*(.085+.93*wireDye5());
}
#define flame5 power5.y
#define seconds5 axis5.w
vec3 diffuse5(){return max(vec3(.002),sky5.rgb/vec3(.535,.72,.92));}
float dim5(){return clamp(dot(sky5.rgb,vec3(.24,.81,.33)),.01,1.3);}
vec3 powerColour5(vec3 rgb){return rgb*diffuse5();}
