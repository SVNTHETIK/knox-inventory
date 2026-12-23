// Broad, quiet bloom and a narrower return near the core. Preserve the colour
// of saturated wire lights while rolling the high end of the luminance curve.
void main(){
    vec2 st=heat(vUv);
    vec3 direct=texture(uPicture,st).rgb;
    vec3 halo=texture(uBloom,st).rgb;
    vec2 dx=vec2(8.7/uSize.x,0.),dy=vec2(.0,8.7/uSize.y);
    vec3 skirt=.25*(texture(uBloom,st+dx).rgb+texture(uBloom,st-dx).rgb+
                    texture(uBloom,st+dy).rgb+texture(uBloom,st-dy).rgb);
    vec3 c=direct+(.67*halo+.39*skirt)*uBloomPower;
    float y=dot(c,vec3(.2126,.7152,.0722));
    float shadow=1.-smoothstep(.041,.44,y);
    float foot=1.-smoothstep(.016,.16,y);
    float open=uAdjust?texelFetch(uMeter,ivec2(0),0).r:1.;
    float warm=smoothstep(.022,.243,c.r-c.b);
    c*=1.+(open-1.)*(1.-.71*smoothstep(.36,.9,y));
    c*=1.+(.16+.224*uOnFoot)*shadow;
    c*=mix(vec3(1.),vec3(.93,1.002,1.089),shadow*(1.-.69*warm));
    c+=vec3(.0051,.0081,.0129)*foot;
    float level=dot(c,vec3(.2126,.7152,.0722));
    float lit=smoothstep(.06,.274,level)*(1.-smoothstep(.46,.79,level));
    c*=1.+.058*lit-.052*foot;
    c+=warm*vec3(.013,.005,.0008)*smoothstep(.1,.4,level);
    float peak=max(c.x,max(c.y,c.z));
    float lift=max(peak-.71,0.);
    float roll=min(peak,.71)+.29*(1.-exp(-3.44827*lift));
    c*=roll/max(peak,1.e-6);
    float lum=dot(c,vec3(.2126,.7152,.0722));
    c=mix(vec3(lum),c,.951+.068*warm+.067*smoothstep(.56,.95,peak));
    vec2 off=(vUv-.5)*vec2(1.11,1.);
    c*=1.-smoothstep(.022,.71,dot(off,off))*mix(.536,.32,uOnFoot);
    c+=(grain(floor(vUv*uSize)+.5)-.5)*(.0079-.0043*foot);
    fragColor=vec4(clamp(c,.0,1.),1.);
}
