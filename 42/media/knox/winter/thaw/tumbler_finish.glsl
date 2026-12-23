
if(cup){
    float lip=smoothstep(.22,.85,abs(n.y));
    float band=1.-smoothstep(.0,.004,abs(p.y-1.216));
    vec2 q=vec2(dot(p.xz,vec2(.83,.57)),p.y);
    q.x-=.27*q.y;
    float paint=cupStroke(q*vec2(75.,21.)+vec2(0.,q.x*6.))+.55*cupStroke(vec2(q.x,q.y+.24*q.x)*vec2(32.,145.));
    float side=1.-nv;
    through*=vec3(.67,.77,.81)*(1.-.38*heel-.22*lip-.18*side-.12*paint);
    reflection*=.32+.72*edge+.42*lip;
    // Rim and scratches scatter only light received by this glass.
    vec3 glint=.14*through+.32*reflection;
    reflection+=glint*(.064+.36*lip+.28*edge+.17*heel+.39*band+.10*side+paint*(.16+.30*side+.13*heel));
}
return through*(1.-rim)+reflection;
