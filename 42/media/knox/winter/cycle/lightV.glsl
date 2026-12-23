// The nearest surfaces see the saturated colour of the glass, the rest
// of the room sees the warmer transmitted filament through the lacquer.
float inverseFalloff(int i,float d2){
    float x=clamp(1.-d2/(uAt[i].w*uAt[i].w),0.,1.);
    if(i==0)return x*x/(.083+d2);
    float r2=max(.0,d2);
    // The diffuse bulb and socket cut the peak right behind the fixture.
    // The second lobe is the clear forward hemisphere of the lens.
    // Keep the saturated pool close to the wall in single-colour modes.
    float roomGain=power5.w>4.5 ? 1.-.5*smoothstep(.22,8.,r2)
                               : 1.+.42*smoothstep(1.2,15.,r2);
    return x*x*(.46/(.208+r2)+1.15/(2.21+r2))*roomGain;
}
