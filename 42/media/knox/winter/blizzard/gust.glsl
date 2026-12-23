// Forward scatter inside the plume, in metres. The three inlets are
// independent, so the gap behind the boards is not as bright as the door.
uniform vec4 uFlurry6; // crest, cross wind, burst amplitude, loose powder
uniform float uPass6;
uniform vec2 uTail6;
float powder6(vec3 m,vec3 flow){
    float z=m.z+8.;
    if(z<0.||z>9.6||uFlurry6.w<.001)return 0.;
    float over=uFlurry6.x-z;
    float advancing=smoothstep(-.4,.91,over)*(1.-smoothstep(5.1,13.2,over))*uFlurry6.z;
    if(uTail6.y>.001){
        float prior=uTail6.x-z;
        advancing=max(advancing,smoothstep(-.4,.91,prior)*(1.-smoothstep(5.1,13.2,prior))*uTail6.y);
    }
    float lightAir=(.09+.77*advancing+.26*uGust*uGust)*uFlurry6.w;
    float scale=.93+.21*z;
    float angle=m.x-z*(uFlurry6.y-.108);
    float door=1.-smoothstep(.11*uPass6,.69*uPass6+.152*z+.031,abs(angle-3.337-uPass6*.5));
    float ledge=1.-smoothstep(.32,.98*scale,abs(angle-1.48));
    float cracks=1.-smoothstep(.27,.75*scale,abs(angle+1.41));
    float ground=exp(-max(.0,m.y-.054)*4.);
    float sill=1.-smoothstep(.08,.98+z*.088,abs(m.y-1.56+z*.117));
    float arch=1.-smoothstep(1.82,2.52,m.y);
    float falloff=(ledge*(sill+.47*ground)+.118*cracks*sill+door*uPass6*(.92+ground)*arch);
    float mass=lightAir*falloff*exp(-z*.41);
    if(mass<.002)return 0.;
    float cloud=noise(flow*vec3(1.3,1.67,.67));
    float band=noise(flow*vec3(3.21,6.17,1.4)+cloud*1.41);
    return mass*(.16+1.13*smoothstep(.22,.85,cloud*.74+.26*band))*(1.+ground*.59);
}
