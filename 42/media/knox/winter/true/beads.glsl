int stud=(iv(16)&&distance(p,uOrigins[3])<distance(p,uOrigins[0]))?3:0;
    // Smooth smoky glass. The cycle pass scales the catchlight with the room.
    vec3 side23=normalize(cross(abs(v.y)<.98?vec3(0.,1.,0.):vec3(0.,0.,1.),v));
    vec3 up23=cross(v,side23);
    vec2 disc23=vec2(dot(n,side23),dot(n,up23));
    float facing23=sat(dot(n,v));
    // Retain the paired glints, but let the room and bead tilt shift their centres.
    vec3 face23=normalize(mat3(uModel)*vec3(.385,.174,.906));
    vec3 source23=normalize(vec3(-.54,.63,.57)+.26*(face23-v));
    vec3 half23=(source23+v)/max(.001,length(source23+v));
    vec2 pos23=vec2(dot(half23,side23),dot(half23,up23));
    pos23*=min(1.,.69/max(.001,length(pos23)));
    float pixel23=clamp(.5*(length(dFdx(n))+length(dFdy(n))),.001,.55);
    float far23=smoothstep(.04,.21,pixel23);
    // Keep a dark centre even when a whole bead occupies only a few pixels.
    pos23.y+=.115+.07*far23;
    pos23.x-=.045*far23;
    pos23*=min(1.,.72/max(.001,length(pos23)));
    vec2 offset23=disc23-pos23;
    vec2 core23=offset23/(vec2(.105,.092)+vec2(.065,.049)*far23);
    vec2 echo23=(offset23-vec2(.19,.084)-.04*pos23)/.049;
    float scoring=mix(.72,.36,far23)*exp(-dot(core23,core23));
    scoring+=.19*(1.-far23)*exp(-dot(echo23,echo23));
    vec3 rimLight=vec3(.95,.77,.55);
    vec3 eyeWear=rimLight*scoring;
    eyeWear=max(eyeWear,rimLight*scoring*.22);
    float lower23=smoothstep(.06,.8,-disc23.y)*smoothstep(.08,.57,facing23);
    eyeWear+=vec3(.026,.012,.005)*lower23*(.34+.66*shaftPower(p));
    eyeWear*=smoothstep(.06,.32,facing23);
    vec3 reflected=environment(p,r,stud,2.1);
