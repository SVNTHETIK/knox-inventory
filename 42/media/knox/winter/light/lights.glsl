// World coordinates in metres. The same 25 emitters drive solids, dust, glass and air.
uniform sampler2D uPointMap;
uniform int uCount;
uniform vec4 uAt[25];
uniform vec3 uTint[25];

const vec2 disk[16]=vec2[](
    vec2(.091,-.127),vec2(-.268,-.053),vec2(.042,.384),vec2(.33,-.294),
    vec2(-.487,.17),vec2(.491,.286),vec2(-.173,-.61),vec2(-.32,.56),
    vec2(.742,-.028),vec2(-.627,-.412),vec2(.147,.816),vec2(.47,-.71),
    vec2(-.872,.249),vec2(.84,.441),vec2(-.354,-.88),vec2(-.23,.964));

mat2 turn(float a) { float c=cos(a),s=sin(a);return mat2(c,s,-s,c); }

vec3 cubeTile(int i,vec3 r,out vec2 lo,out vec2 hi,out float cell) {
    vec3 a=abs(r);
    int f;
    vec3 dir;
    if(a.x>=a.y && a.x>=a.z){dir=vec3(r.zy,a.x);f=r.x>=0.?0:1;}
    else if(a.y>=a.z){dir=vec3(r.xz,a.y);f=r.y>=0.?2:3;}
    else {dir=vec3(r.xy,a.z);f=r.z>=0.?4:5;}
    cell=i==0?512.:192.;
    // Tile zero has its own row. String lights are three cubes to a row.
    uint slot=uint(i-1);
    lo=i==0?vec2(512*f,0):vec2(192.*float(6u*(slot%3u)+uint(f)),512.+192.*float(slot/3u));
    vec2 uv=lo+cell*(.5+.5*dir.xy/max(dir.z,.00001));
    hi=lo+cell-.51;
    lo+=.51;
    return vec3(uv,dir.z);
}

float hitDistance(vec2 uv,int i){
    float near=i==0?.022:.046;
    float far=uAt[i].w;
    float z=texelFetch(uPointMap,ivec2(uv),0).r;
    return near*far/(far-z*(far-near));
}

float lineOfSight(vec3 p,int i) {
    vec2 lo,hi;float s;
    vec3 q=cubeTile(i,p-uAt[i].xyz,lo,hi,s);
    return step(q.z-.002,hitDistance(clamp(q.xy,lo,hi),i));
}

// Use the measured separation of blocker and receiver to grow the filter footprint.
// Correct neighbouring depths against the local plane on sloping, grazing surfaces.
float lampVisibility(vec3 p,vec3 n,int i,float nf) {
    vec3 r=p-uAt[i].xyz;
    vec2 lo,hi;float s;
    vec3 q=cubeTile(i,r,lo,hi,s);
    float texel=2.*q.z/s;
    float bias=max(.00065,texel*(.36+1.12*(1.-nf)));
    float depth=q.z-bias;
    float blocker=hitDistance(clamp(q.xy,lo,hi),i);
    float umbra=step(blocker,depth);
    float delta=max(0.,depth-blocker);
    float width=i==0?.031:.013;
    float reach=clamp(width/max(texel,.00001),1.2,i==0?6.5:3.0);
    float nblock=umbra;
    for(int k=0;k<4;k++){
        vec2 shift=disk[k+4]*reach;
        float z=hitDistance(clamp(q.xy+shift,lo,hi),i);
        if(z<depth-texel*length(shift)*(1.-nf)){
            nblock+=1.;
            delta+=depth-z;
        }
    }
    if(nblock<.5)return 1.;
    float gap=delta/nblock;
    float penumbra=clamp(width*gap/max(.035,q.z-gap)/max(texel,.00001),.78,i==0?24.:5.);
    float lit=0.;
    int samples=i==0?24:6;
    for(int k=0;k<samples;k++){
        vec2 shift=penumbra*(k>=16?turn(1.56)*disk[k-13]:disk[k])*(i==0?1.:1.48);
        float depthAt=hitDistance(clamp(q.xy+shift,lo,hi),i);
        lit+=smoothstep(-.4,.4,(depthAt-depth)/max(texel,.00001)+length(shift)*(1.-nf)*.93);
    }
    return lit/float(samples);
}

float inverseFalloff(int i,float d2) {
    float x=clamp(1.-d2/(uAt[i].w*uAt[i].w),0.,1.);
    return x*x/(d2+(i==0?.083:.126));
}
