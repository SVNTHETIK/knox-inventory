// Do this only for the existing 1x1 walking autofocus pass. A chair
// leg should not steal focus when the landscape is visible on both sides.
// A broad board, a lintel or the jamb still fills the measuring area.
uniform float uWindow;
float throughSash(float centerRange,vec2 aspect){
    if(uWindow<=0.||centerRange<.213)return centerRange;
    float left=0.,right=0.,top=0.,bottom=0.,sum=0.,count=0.;
    for(int j=-2;j<=2;j++){
        for(int i=-2;i<=2;i++){
            if(abs(i)+abs(j)<2)continue;
            vec2 uv=vec2(.5)+vec2(i,j)*aspect*.076+uShift;
            float dioptre=mix(uRange.x,uRange.y,textureLod(uDepth,uv,0).r);
            float distant=1.-smoothstep(.146,.213,dioptre);
            if(i<0)left+=distant;
            if(i>0)right+=distant;
            if(j>0)top+=distant;
            if(j<0)bottom+=distant;
            sum+=dioptre*distant;count+=distant;
        }
    }
    // Corners contribute to both axes. Prefer views through several gaps
    // and keep the original focus if the samples see just one edge.
    float opposing=max(min(left,right),min(top,bottom));
    float k=smoothstep(2.,4.,opposing)*smoothstep(6.,10.,count);
    return mix(centerRange,clamp(sum/max(count,1.),.045,.17),uWindow*k);
}
