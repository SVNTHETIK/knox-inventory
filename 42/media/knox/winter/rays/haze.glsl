// The smoke ribbon spans a moving shadow boundary even within one puff.
    if(kind!=0){
        float t=uWeather.x;
        vec3 a=aPlace.xyz*1.22;
        float roll=sin(a.y*12.7-2.91*t+1.43*a.x)+.62*cos(a.z*8.46-1.83*t);
        float rising=kind==1?smoothstep(0.,.48,a.y-1.22*uEmber.y):.22;
        float swell=rising*size*(.35+.46*uWeather.y);
        vec3 bend=vec3(roll*.42+uWeather.y*.67,.12*sin(a.x*5.-3.2*t),.49+.21*roll)*swell;
        vec3 curl=(uRight*aCorner.y+uUp*aCorner.x)*swell*.14*roll;
        vec3 corner=aPlace.xyz+bend+curl+(uRight*aCorner.x+uUp*aCorner.y)*size;
        gl_Position=uViewProj*vec4(corner,1.);
        alpha*=.93+.14*sin(a.y*14.-3.5*t+1.63*a.x);
        vec3 edge=(uLightViewProj*vec4(corner,1.)).xyz*.5+.5;
        float pass=0.;
        if(min(edge.x,edge.y)>0. && max(edge.x,edge.y)<1.&& edge.z<1.)
            pass=step(edge.z-.00026,textureLod(uShadow,edge.xy,0.).x);
        float part=mix(lit,pass,.73);
        vec3 p=corner*1.22;
        float v=shaftPower(p);
        vec3 base=colour-mix(uDark[kind],uLit[kind],lit);
        vec3 diffuse=uDark[kind];
        // The large, clear opening still fills an unlit wisp when the narrow
        // direct ray is blocked. Reserve the sharp blue-white edge for the ray.
        vec3 opening=vec3(1.16,2.1,-8.)-p;
        float sky=1./(1.+dot(opening,opening)*.052);
        diffuse+=vec3(.10,.146,.196)*sky*mix(.62,1.,v);
        vec3 direct=uLit[kind]*vec3(.94,1.02,1.12)*v*(kind==1?1.73:1.08);
        colour=base+mix(diffuse,direct,part);
        if(kind==1){
            float d=distance(p,vec3(-1.52,1.17,4.03));
            colour+=vec3(.09,.033,.01)*max(0.,1.-d*.51);
            alpha*=1.16+.19*part;
        }
    }
    vColor = max(colour, uDark[kind]*.72);
