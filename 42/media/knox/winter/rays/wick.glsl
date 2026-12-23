// The glass is a solid mesh in the original preview. Both brass guards
// cross just inside it for a few millimetres. Continue their exact paths
// through the outer pane so that the wires remain whole even in close-up.
vec3 throughGuard(vec3 color,vec3 p,vec3 ray,float signX) {
    vec3 a=vec3(signX*.034,-.024,-.044);
    vec3 b=vec3(signX*-.038,.083,-.064);
    vec3 axis=normalize(b-a);
    float k=dot(ray,axis);
    vec3 s=a-p;
    float t=(dot(s,ray)-k*dot(s,axis))/max(.0001,1.-k*k);
    float h=clamp(k*t-dot(s,axis),0.,length(b-a));
    vec3 delta=p+ray*t-(a+h*axis);
    float d=length(delta);
    float width=clamp(fwidth(d)*.69,.00014,.0018);
    float opacity=1.-smoothstep(.0027-width,.0027+width,d);
    opacity*=smoothstep(-.005,-.002,t)*(1.-smoothstep(.018,.034,t));
    vec3 facing=normalize(cross(axis,ray)+vec3(1e-6));
    float side=dot(delta,facing)/.0027;
    vec3 brass=vec3(.078,.050,.014)*(.76+.31*side)
              +vec3(.27,.155,.040)*exp(-pow(abs(side-.63)*5.7,2.))*uFire;
    return mix(color,brass,opacity*.987);
}

// Ray integral in the lamp's measured local profile. The flame is rooted at
// the wick, while its head follows the same air current as the local shadow.
vec3 oilChimney(vec3 p,vec3 toEye,vec3 n) {
    vec3 wick=vec3(-1.52,1.104,4.03);
    vec3 rel=p-wick;
    float t=uWeather.x;
    float gust=uWeather.y;
    float feed=1.-.73*uWickDown;
    float flicker=sin(6.7*t+.94*sin(t*4.17))+sin(t*12.16)*.42;
    float height=(.115+.008*flicker-.009*gust)*feed;
    vec2 shift=uAt[0].xz-wick.xz;
    vec3 radial=normalize(vec3(rel.x,0.,rel.z));
    float lip=.37*smoothstep(.04,.072,rel.y)*(1.-smoothstep(.10,.141,rel.y))-.27*(1.-smoothstep(-.024,.018,rel.y));
    vec3 pane=normalize(radial+vec3(0,lip,0));
    if(dot(pane,toEye)<0.)pane=-pane;
    float border=1.-sat(dot(pane,toEye));
    vec3 ray=normalize(mix(-toEye,refract(-toEye,pane,.6667),.168));
    float warmth=0.,body=0.,hot=0.,foot=0.;
    for(int k=0;k<44;k++){
        vec3 a=rel+ray*((float(k)+.5)*.00345);
        float y=a.y/height;
        if(y<-.045||y>1.12)continue;
        float center=smoothstep(-.012,.084,y)*(1.-smoothstep(.77,1.09,y));
        vec2 wav=vec2(sin(t*8.61-6.1*y+.48*sin(6.7*t)),sin(10.3*t-7.3*y));
        vec2 bend=shift*(.02+y*1.7)+wav*y*y*vec2(.006,.0038);
        float d2=dot(a.xz-bend,a.xz-bend);
        float radius=.0168*(.75+.25*feed)*(.42+.58*smoothstep(-.055,.237,y))*
            (1.-.934*smoothstep(.22,1.07,y))*(1.+.11*wav.x);
        float along=d2/(radius*radius);
        float jacket=exp(-abs(along-.72)*2.1);
        float fuel=1.-.96*(1.-smoothstep(.115,.345,y))*exp(-along*2.7);
        warmth+=center*exp(-d2/.00067);
        body+=center*(jacket*.78+exp(-along*.96)*.61)*fuel;
        hot+=center*exp(-along*4.4)*smoothstep(.074,.29,y)*(1.-smoothstep(.37,.84,y));
        foot+=center*exp(-abs(along-.38)*2.5)*(1.-smoothstep(.02,.18,y));
    }
    // A blackened upper lip, a reflection displaced by the curved outer pane,
    // a faint blue base, a luminous inner core, and an amber outer envelope.
    float soot=1.-.82*smoothstep(.072,.148,rel.y);
    float shadowWick=1.-smoothstep(.0024,.005,length(rel.xz-toEye.xz*max(0.,dot(rel.xz,toEye.xz)/max(.001,dot(toEye.xz,toEye.xz)))));
    float a=atan(rel.x,rel.z);
    float veil=.96+.036*sin(24.*a+sin(rel.y*63.));
    float shell=exp(-pow(abs((rel.y-.042)/.061),2.));
    vec3 gas=vec3(1.,.181,.012)*(.032*warmth)+vec3(1.,.32,.031)*(.215*body)
            +vec3(1.,.691,.223)*(.42*hot)+vec3(.039,.133,.66)*(.076*foot);
    vec3 chimney=vec3(.061,.0105,.0011)*(.51+1.24*shell+.63*border)*soot*veil;
    chimney*=1.-.96*shadowWick*(1.-smoothstep(-.002,.013,rel.y));
    vec3 r=reflect(-toEye,pane);
    vec3 highlights=environment(p,r,2,1.43)*(.26+.63*border*border);
    highlights+=vec3(.30,.43,.54)*environmentWindow(p,r,.085)*(.39+.38*border);
    vec3 through=refract(-toEye,pane,.675);
    vec3 refracted=environment(p+.087*through,normalize(through*.63-toEye*.37),2,2.)*vec3(.42,.295,.185);
    if(enabled(OPTICS)){
        vec3 wall=passGlass(p,toEye,pane,vec3(0.,1.,0.),wick,1.89,2,1.0003,.00265);
        refracted=wall*vec3(.56,.443,.316)*(.81-.52*border);
    }
    // A long reflection from the curved glass wall and the dimmer rear interface.
    float back=pow(abs(dot(radial,normalize(vec3(toEye.x+.006,0.,toEye.z)))),.5);
    float sliver=exp(-pow(abs(back-.726)/.039,2.));
    float lipLight=.78*exp(-abs(rel.y-.099)*290.)+.22*exp(-abs(rel.y-.014)*170.);
    highlights+=vec3(.086,.048,.021)*(sliver+.63*border*border+.8*lipLight)*soot;
    float fillet=(.54+2.6*pow(border,4.))*uFire;
    highlights+=vec3(.076,.031,.005)*fillet*shell*(1.+.21*sin(a*39.));
    vec3 color=gas*mix(.94,.38,border*border)+chimney;
    // Compress the broad shoulder before it reaches the room's bloom.
    color=color/(1.+color*vec3(.18,.419,.53));
    // Luminous inner cone at the wick. The outside of the flame stays amber.
    float heart=1.-exp(-.38*hot-.071*body);
    color+=vec3(3.76,2.38,.915)*heart*heart;
    color=color*mix(uFire,sqrt(uFire),.42)+refracted;
    vec3 nearRay=normalize(mix(-toEye,ray,.58));
    color+=min(highlights,vec3(.50,.45,.34));
    color=throughGuard(color,rel,nearRay,1.);
    color=throughGuard(color,rel,nearRay,-1.);
    return color;
}
