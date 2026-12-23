// Wear and lay in the toy's local frame. Short, dense pile at the muzzle,
    // longer tufts around the cheeks and on the tail, flattened at the joins.
    float cheek=smoothstep(.046,.142,abs(pos.x-.041))*smoothstep(.17,.24,pos.y);
    float seam=1.-smoothstep(.0,.0045,abs(pos.x-.0412));
    float patchiness=.5+.5*sin(pos.x*163.+sin(pos.y*121.37)+7.*seed)*cos(pos.z*172.-pos.y*36.);
    float bulk=(.72+.57*patchiness+.45*cheek)*(1.-.51*seam);
    vec3 pile=vec3((pos.x-.04)*3.1+.19*sin(pos.y*34.),-.55+.29*cheek,.11*sin(pos.y*37.));
    vec3 tip=normalize(vec3(pos.w,uv.xy)+pile*.72+vec3(.44*cos(seed*60.),-.14+.28*strand,.27*sin(seed*76.)));
    vec3 axis=normalize(uNormalMat*tip);
    float hair=bulk*mix(.00087,.00283,seed*seed);
