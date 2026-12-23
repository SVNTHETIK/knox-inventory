// Trace a finite beam through the curved wall and deposit flux on the two wood
// receivers. A dense set of landing positions focusses light without a painted ring.
uniform vec3 uBase3,uTip3,uOil3;
uniform int uPresent;
uniform float uFlame3,uFest3;
flat out vec3 vPower;
flat out int vPane;
flat out vec3 vLocus;
const float PI=3.141592654;
float rnd(vec2 p){
    vec3 q=fract(p.xyx*vec3(.1031,.103,.0973));
    q+=dot(q,q.yzx+33.33);
    return fract((q.x+q.y)*q.z);
}
float paper(float h){return smoothstep(.036,.043,h)*(1.-smoothstep(.146,.153,h));}
void main(){
    gl_Position=vec4(3.,3.,1.,1.);
    gl_PointSize=1.;
    int source=gl_VertexID/(128*128);
    int index=gl_VertexID%(128*128);
    vec2 grid=vec2(index%128,index/128);
    vec2 samples=(grid+vec2(rnd(grid),rnd(grid.yx+7.61)))/128.;
    vPower=vec3(0.);
    vPane=source==2?1:0;
    vec3 outPoint,direction;
    vec2 local;
    if(source<2){
        if((uPresent&4)==0)return;
        vec3 axis=normalize(uTip3-uBase3);
        float h=.006+samples.y*.274;
        float neck=smoothstep(.166,.224,h);
        float radius=mix(.041,.015,neck);
        vec3 centre=uBase3+axis*h;
        vec3 origin=source==0?vec3(.9,2.77,-7.95):uOil3;
        vec3 dir=normalize(centre-origin);
        vec3 across=cross(axis,dir);
        if(dot(across,across)<.001)return;
        vec3 side=normalize(across);
        float lateral=(samples.x*2.-1.)*.978;
        vec3 normal=normalize(cross(axis,side))*sqrt(1.-lateral*lateral)+side*lateral;
        vec3 entry=centre+radius*normal;
        float tilt=1.-abs(neck-.5)*2.;
        vec3 face=normalize(normal+axis*.41*tilt);
        vec3 incident=normalize(entry-origin);
        float density=mix(1.411,1.086,smoothstep(.147,.163,h));
        vec3 inner=refract(incident,face,1./density);
        vec3 transverse=inner-axis*dot(inner,axis);
        float travel=-2.*radius*dot(transverse,normal)/max(.001,dot(transverse,transverse));
        if(travel<=.0||travel>.29)return;
        float rearH=h+travel*dot(inner,axis);
        if(rearH<.003||rearH>.29)return;
        outPoint=entry+inner*travel;
        vec3 rear=normalize(radius*normal+transverse*travel+axis*.014*tilt);
        direction=refract(inner,-rear,density);
        if(direction.y>-.005)return;
        vec3 hit=outPoint+direction*((1.1031-outPoint.y)/direction.y);
        if(outPoint.y<1.102||distance(hit.xz,uBase3.xz)<.039)return;
        local=(hit.xz-uBase3.xz)/.80;
        float filter=(1.-paper(h))*(1.-paper(rearH));
        vec3 flux=source==0?vec3(.0111,.0062,.0027)*shaftPower(entry):vec3(.0089,.0038,.00072)*uFlame3;
        vPower=.66*flux*exp(-vec3(2.6,14.1,28.6)*travel)*filter*(1.-.55*neck)*smoothstep(.0,.43,-dot(incident,face));
        gl_PointSize=8.75;
    }else{
        // Inner surface of the lamp. The narrow waist and the lower shoulder
        // change the slope of each interface and the landing distance on wood.
        float angle=samples.x*2.*PI;
        vec3 radial=vec3(cos(angle),0.,sin(angle));
        float h=mix(1.077,1.156,samples.y);
        float lower=smoothstep(1.077,1.119,h);
        float radius=.052+.010*lower;
        float slope=.36*max(.0,1.-pow(abs((h-1.098)/.021),2.));
        vec3 entry=vec3(-1.52,h,4.03)+radial*(radius-.0034);
        vec3 light=uOil3+vec3(0.,(rnd(grid+12.)-.5)*.043,0.);
        vec3 incident=normalize(entry-light);
        vec3 normal=normalize(radial-vec3(0.,slope,0.));
        vec3 inner=refract(incident,-normal,.664);
        outPoint=entry+inner*(.0034/max(.21,dot(inner,normal)));
        float rearSlope=.372*max(.0,1.-pow(abs((outPoint.y-1.096)/.023),2.));
        vec3 rear=normalize(radial-vec3(0.,rearSlope,0.));
        direction=refract(inner,-rear,1.506);
        if(direction.y>-.013)return;
        vec3 hit=outPoint+direction*((.96-outPoint.y)/direction.y);
        local=(hit.xz-vec2(-1.52,4.03))/1.2;
        float cage=smoothstep(.029,.092,abs(radial.z-.042));
        float skirt=smoothstep(.118,.185,length(local)*1.2);
        vPower=vec3(.0057,.00236,.00043)*skirt*uFlame3*(.24+.76*cage);
        gl_PointSize=7.6;
    }
    if(max(abs(local.x),abs(local.y))>.488)return;
    vec2 uv=vec2((local.x+.5+float(vPane))*.5,local.y+.5);
    vLocus=vec3(uv*vec2(768.,384.),.5*gl_PointSize);
    gl_Position=vec4(uv*2.-1.,0.,1.);
}
