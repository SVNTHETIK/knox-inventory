// Distributed ray gathering. Every frame the room and counter receive the
// live irradiance of the surfaces their 24 rays see, including bulbs and flame.
// Broad moving shapes replace the surface at the end of a blocked link.
uniform sampler2D uPaths;
float crosses(vec3 p,vec3 d,float d2,vec3 c,float radius){
    float t=clamp(dot(c-p,d)/d2,0.,1.);
    vec3 miss=p+t*d-c;
    return (1.-smoothstep(.68,1.18,dot(miss,miss)/(radius*radius)))*smoothstep(.01,.08,t);
}
void main(){
    ivec2 at=ivec2(gl_FragCoord.xy);
    bool nearBar=at.y>=288;
    if(!nearBar&&at.x>=32){fragColor=vec4(0.);return;}
    int s=nearBar?at.y-288:at.y;
    int index=nearBar?9216+s*64+at.x:s*32+at.x;
    vec3 p=nearBar?vec3(-3.835,1.113,.255)+vec3(at.x,s%12,s/12)*.05
                 :vec3(-6.2,.078,-8.05)+vec3(at.x,s%9,s/9)*vec3(.4,.38,.4);
    vec3 energy=vec3(0.);
    float blocked=0.;
    ivec2 start=ivec2((index&31)*48,index/32);
    for(int k=0;k<24;k++){
        vec4 a=texelFetch(uPaths,start+ivec2(k*2,0),0);
        vec4 b=texelFetch(uPaths,start+ivec2(k*2+1,0),0);
        vec3 delta=a.xyz;
        float d2=max(dot(delta,delta),.00001);
        float mask=0.;
        vec3 replacement=vec3(.126,.112,.099);
        if(nearBar||distance(p,uBody)<1.9){
            mask=max(crosses(p,delta,d2,uBody,.119),crosses(p,delta,d2,uHead,.122));
            if((uPresent&4)!=0){
                float bottle=max(crosses(p,delta,d2,mix(uBase3,uTip3,.19),.049),
                               crosses(p,delta,d2,mix(uBase3,uTip3,.47),.055));
                if(bottle>mask)replacement=vec3(.189,.044,.014);
                mask=max(mask,bottle);
            }
        }
        if(!nearBar){
            for(int j=0;j<3;j++)
                if(uActors[j].w>.01)mask=max(mask,crosses(p,delta,d2,uActors[j].xyz,uActors[j].w*.51));
            if(p.z< -4.)mask=max(mask,crosses(p,delta,d2,uDoor3,.53));
        }
        vec3 colour=vec3(0.);
        if(a.w>=0.){
            int rgb=int(a.w);
            vec3 pigment=vec3(rgb&255,(rgb>>8)&255,(rgb>>16)&255)/255.;
            pigment*=pigment;
            vec3 n=b.xyz;
            vec3 q=p+delta+.005*n;
            vec3 sky=skyAt(q)*(.064+.035*n.y+clearSky(q)*b.w*2.7);
            vec3 light=vec3(0.);
            if(q.z>-1.64)light+=localLight(q,n,0)*vec3(1.59,1.35,1.02);
            if(q.z< -3.72)light+=fromWire(q,n)*1.23;
            colour=pigment*(sky+light);
        }else if(delta.z<0.&&p.z< -4.){
            float along=(-8.-p.z)/delta.z;
            vec3 opening=p+delta*along;
            if(opening.x> -2.55&&opening.x<4.2&&opening.y>.82&&opening.y<2.88)
                colour=skyAt(opening)*.024;
        }
        float weight=1./(1.+d2*(nearBar?.56:.092));
        vec3 indirect=replacement*(vec3(.110,.123,.14)+vec3(.19,.084,.024)*uFlame3);
        energy+=min(mix(colour,indirect,mask),vec3(.75))*weight;
        blocked+=mask;
    }
    fragColor=vec4(energy/24.,blocked/24.);
}
