// The smoke ribbon spans a moving shadow boundary even within one puff.
    if(kind!=0){
        vec3 corner=aPlace.xyz+(uRight*aCorner.x+uUp*aCorner.y)*size*.78;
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
