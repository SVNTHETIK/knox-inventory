// Pin-size reflections live on the normal sphere. Distance in half-vector
// space is well behaved also on the silhouette of a polished round eye.
// An enamelled advertisement behind real cracked glass at the back bar.
// Restrict the reflection to the inset glass. The door and frame remain matte.
vec3 sign5(vec3 p,vec3 v,vec3 paint){
    if(abs(p.z-4.305)>.0017||abs(p.x)>1.002||p.y<1.208||p.y>2.336)return vec3(0.);
    vec2 gap=vec2(1.002-abs(p.x),.564-abs(p.y-1.772));
    float edge=smoothstep(.0,.049,min(gap.x,gap.y));
    vec2 toCrack=p.xy-vec2(-.493,1.976);
    float shard=floor(atan(toCrack.y,toCrack.x)*2.387);
    float stress=1.-smoothstep(.0,.47,length(toCrack));
    vec2 turn=vec2(sin(shard*17.53),cos(shard*8.15))*(.0028+.019*stress);
    vec3 n=normalize(vec3(turn+vec2(.00067,.0029),-1.));
    vec3 r=reflect(-v,n);
    float dull=clamp(dot(paint,vec3(.39,.55,.06))*3.,.14,1.);
    float grazing=1.-clamp(dot(n,v),0.,1.);
    vec3 reflected=pointsInGlass(p,r,5740.);
    vec3 sky=sky5.rgb*environmentWindow(p,r,.054)*.092;
    return edge*(.34+.66*dull)*(1.+2.8*grazing*grazing)*(sky+.157*reflected);
}
// Direct lamps are behind the toy. The coloured return from the curved glass
// on the two shelves is visible on the front of the polished buttons. Use the
// measured centres and radii of the old bottles, not fixed screen coordinates.
vec3 return5(vec3 pos,vec3 view,vec3 n,vec3 bottle,float radius,float pixel){
    vec3 axis=bottle-pos;
    float len=length(axis);
    if(len<.1)return vec3(0.);
    vec3 dir=axis/len;
    vec3 bisect=normalize(dir+view);
    vec3 offset=n-bisect;
    float width=radius/len;
    float scale=.000286+width*width+pixel*pixel*.57;
    if(dot(offset,offset)>13.*scale)return vec3(0.);
    vec3 sum=vec3(0.);
    for(int k=1;k<uCount;k++){
        vec3 ray=uAt[k].xyz-bottle;
        float range=length(ray);
        vec3 l=ray/range;
        vec3 cap=normalize(l-dir);
        vec3 point=bottle+cap*radius;
        vec3 source=normalize(normalize(point-pos)+view);
        float mask=bulbVisibility(point,k,max(.09,dot(l,cap)));
        // A curved band in a moulded neck only focuses incoming rays along
        // a narrow interval of the surface.
        float groove=dot(cap,vec3(.84,.24,.0))+(bottle.x>0.?.329:(bottle.x< -2.?.154:.051));
        float band=exp2(-groove*groove*3620.);
        vec3 delta=n-source;
        float kernel=exp2(-dot(delta,delta)/scale)*.00059/scale;
        sum+=mask*band*kernel*uTint[k]*(.49/(1.+.0081*range*range));
    }
    return sum;
}
vec3 catches5(vec3 p,vec3 v,vec3 n,float edge){
    if(uCount<2)return vec3(0.);
    float pixel=clamp(.39*(length(dFdx(n))+length(dFdy(n))),.003,.24);
    float wide=.00062+pixel*pixel*.44;
    float cover=.00062/wide;
    vec3 shine=vec3(0.);
    for(int k=1;k<uCount;k++){
        vec3 delta=uAt[k].xyz-p;
        float d2=dot(delta,delta);
        vec3 l=delta*inversesqrt(max(d2,1.e-5));
        vec3 dir=v+l;
        vec3 m=dir*inversesqrt(max(dot(dir,dir),1.e-6));
        vec3 chord=n-m;
        float dist=dot(chord,chord);
        if(dist>wide*14.+.012)continue;
        float hilite=exp(-dist/wide)*cover;
        float halo=exp(-dist/(.006+wide))*.086;
        vec3 colour=max(vec3(.0),uTint[k]-.017*filament5);
        float mask=bulbVisibility(p+n*.00064,k,max(.03,dot(l,n)));
        shine+=colour*mask*(hilite+halo)*(.98+edge*.72)/(1.+d2*.0068);
    }
    shine+=return5(p,v,n,vec3(-2.106,1.649,4.195),.034,pixel);
    shine+=return5(p,v,n,vec3(-1.628,1.791,4.182),.036,pixel)*.81;
    shine+=return5(p,v,n,vec3(.856,1.36,4.19),.041,pixel);
    return shine;
}
