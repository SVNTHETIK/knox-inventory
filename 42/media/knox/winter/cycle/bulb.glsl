// The glass is a revolved, closed pear. The leads and the glowing tungsten
// arch live behind the front wall; project them in the glass' local view.
// Integrate the sub-pixel wire over its footprint rather than drawing a sprite.
float metalHash5(vec2 p){
    vec3 q=fract(p.xyx*vec3(.1031,.1030,.0973));
    q+=dot(q,q.yzx+33.33);
    return fract((q.x+q.y)*q.z);
}
vec3 cordGlass5(vec3 pos,vec3 n,vec3 v,vec2 uv,int id){
    vec3 r=reflect(-v,n);
    float edge=pow(clamp(1.-dot(n,v),0.,1.),2.7);
    vec3 colour=power5.w>4.5 && id>0 && id<uCount ? wireDye5() : vTint.rgb;
    float x=dot(n,normalize(vec3(v.z,.0001,-v.x)));
    float h=uv.y;
    float pixel=clamp(.63*(fwidth(x)+fwidth(h)),.002,.95);
    float scratch=metalHash5(floor(uv*vec2(99.,76.)));
    float seed=pos.x*4.+pos.y*3.;
    float swirl=sin(h*42.+2.77*sin(uv.x*31.+seed))*.5+.5;
    float scuff=(.025*swirl+.034*(scratch-.5))*(1.-smoothstep(.028,.22,pixel));
    // The dull back of the reflector, a bright rim of lacquer and two
    // distorted panes reflected by the front curvature.
    float shell=(1.-h*.19)*(.56+.44*pow(max(0.,1.-x*x),.38));
    vec3 scatter=colour*(.087+.165*edge+.059*swirl)*(.011+.73*dim5()+.10*filament5);
    float voltage=.0;
    if(id>0&&id<uCount){
        voltage=dot(uTint[id],vec3(1.))/max(.05,.52*dot(colour,vec3(1.))+.096);
        // Keep 80% of the filament brightness with 40% transmitted light.
        if(power5.w>4.5)voltage*=2.;
    }
    vec3 facing=mix(vec3(.39,.17,.073),vec3(.13,.21,.23),smoothstep(-.4,.74,r.y));
    vec3 casing=colour*colour*vec3(.24,.23,.22)*(.004+.87*dim5()+.11*filament5)*(.7+.3*n.y);
    casing+=colour*.003*flame5+facing*(.069+.14*edge)*dim5();
    vec4 wire;
    vec3 through=glass5(pos,n,v,id,colour,swirl,wire);
    float coil=wire.x,stem=wire.y,side=abs(x);
    float inner=.65*wire.w+.35*exp2(-7.3*x*x-19.4*(h-.416)*(h-.416));
    float nub=1.-smoothstep(.018,.19,abs(.925-h));
    float rim=1.-smoothstep(.008,.045,abs(.863-side));
    float lip=exp(-abs(h-.09)*28.);
    vec3 dye=pow(max(vec3(.01),colour),vec3(1.42));
    vec3 hot=mix(dye,vec3(1.,.685,.254),.081);
    vec3 archColour=mix(vec3(1.,.646,.214),colour,.32);
    vec3 hard=vec3(1.,.879,.597);
    // Mottled, imperfect colour coating. The ceramic base still shades the neck.
    float neck=smoothstep(-.02,.16,h);
    float inside=voltage*(.34+.67*neck)*(.89+.11*swirl+scuff);
    vec3 lit=inside*hot*(.19+.44*shell+1.18*inner+.24*rim+.27*nub);
    lit+=inside*archColour*(.27*inner+1.48*pow(inner,4.));
    lit+=voltage*(coil*(hard*7.26+colour)+lip*.28*hot+.153*hard*wire.w);
    lit+=voltage*.145*colour*edge;
    vec3 body=(casing+scatter)*(.18+.21*shell+scuff)+lit+.74*through;
    body=mix(body,body*.49+(.017*sky5.rgb+.033*hot*voltage),.83*wire.z);
    body*=max(.068,1.-stem*(.77-.22*min(voltage,1.))-.67*coil*(1.-min(voltage,1.)));
    vec2 g=r.xy+vec2(.045*swirl,.013*sin(12.*uv.x));
    float pane=(1.-smoothstep(.057,.111+pixel,abs(abs(g.x+.29)-.121)))*
        (1.-smoothstep(.22,.26+pixel,abs(g.y-.22)))*smoothstep(.2,.92,abs(r.z));
    float pin=pow(max(dot(r,normalize(vec3(.54,.44,.74))),0.),141.);
    float line=exp(-112.*abs(x-.71+.066*sin(5.*h)))*smoothstep(.0,.15,h)*(1.-smoothstep(.57,.84,h));
    vec3 gloss=(.17*pane+.78*pin+.34*line)*mix(sky5.rgb,vec3(.83,.79,.69),.018+.56*min(1.,voltage));
    gloss+=edge*(.012*diffuse5()+vec3(.016,.01,.004)*flame5);
    int nearId=max(1,id-1);
    if(uCount>1){
        for(int i=nearId;i<=min(uCount-1,nearId+2);i++){
            if(i==id)continue;
            vec3 delta=uAt[i].xyz-pos;
            float a=max(0.,dot(normalize(delta),r));
            gloss+=uTint[i]*exp2((a-1.)*83.)*.64/(1.+12.*dot(delta,delta));
        }
    }
    // The thin brightly reflected edge stays even when the filament cools.
    float insideEdge=exp(-19.*abs(dot(n,v)-.39))*(.28+swirl*.32);
    gloss+=insideEdge*(.093*sky5.rgb+.127*hot*voltage);
    return max(vec3(0.),body+gloss);
}
vec3 hanging5(vec3 p,vec3 n,vec3 v){
    int i=int(floor(vTint.a+.5));
    if(vFinish==43)return cordGlass5(p,n,v,vUv,i);
    bool metal=vFinish==42||vFinish==44||vFinish==45;
    vec3 r=reflect(-v,n);
    float edge=pow(1.-clamp(dot(n,v),.0,1.),3.);
    vec3 light=sky5.rgb*(.063+.038*n.y)+vec3(.005,.002,.001)*flame5;
    vec3 glint=sky5.rgb*(metal?.045:.006)*pow(max(0.,dot(r,normalize(vec3(-.84,.77,.68)))),9.);
    if(uCount>1){
        for(int k=1;k<uCount;k++){
            vec3 d=uAt[k].xyz-p;
            float range=dot(d,d);
            if(range>1.82)continue;
            vec3 l=d*inversesqrt(max(range,.0001));
            float up=k==i?.07:1.;
            vec3 incident=uTint[k]*up*.155/(.016+range);
            light+=incident*max(0.,dot(n,l));
            glint+=incident*pow(max(0.,dot(r,l)),metal?29.:11.)*(metal?.31:.028);
        }
    }
    float lines=sin(vUv.x*75.398);
    float age=.93+.09*lines+.1*metalHash5(floor(vUv*96.));
    vec3 colour=vTint.rgb*age;
    if(vFinish==40)colour*=.88+.12*sin(vUv.y*219.);
    if(vFinish==45)colour*=.49;
    return colour*(light+.016)+glint+(edge*.011)*(sky5.rgb+filament5);
}
