// Integrate the visible part of a march interval independently of its fog sample.
// The offset is spatially interleaved but does not change with the frame number.
uniform sampler2DShadow uShaftDepth;
float shaftCoverage(vec3 center,vec3 stepLs,float phase){
    // Every offset is in [-.5,.5). Reject only intervals with no valid tap.
    // Include a guard for rounding. A negative z can still pass this test.
    vec3 reach=abs(stepLs)*.50001+vec3(.000001);
    if(any(lessThan(center.xy+reach.xy,vec2(0.)))||
       any(greaterThan(center-reach,vec3(1.))))return 0.;
    float visible=0.;
    for(int s=0;s<6;s++){
        vec3 at=center+stepLs*((float(s)+phase)/6.-.5);
        if(min(at.x,at.y)>=0. && max(at.x,at.y)<=1. && at.z<1.){
            visible+=textureLod(uShaftDepth,vec3(at.xy,at.z-.00014),0.);
        }
    }
    return visible/6.;
}
