#version 330 core
// Meter a soft central region, in log space. Limit isolated highlights and
// preserve the difference between looking at snow and looking under the bar.
uniform sampler2D uPicture,uPrior;
uniform vec2 uStepEye;
out float value;
void main(){
    float sum=0.,weight=0.,white=0.;
    for(int y=0;y<10;y++)for(int x=0;x<16;x++){
        vec2 st=(vec2(x,y)+.5)/vec2(16.,10.);
        vec3 col=textureLod(uPicture,st,0.).rgb;
        float brightness=clamp(dot(col,vec3(.2126,.7152,.0722)),.036,.76);
        vec2 q=st-.5;
        float w=exp(-8.*dot(q,q));
        sum+=w*log2(brightness);
        white+=w*smoothstep(.35,.68,brightness);
        weight+=w;
    }
    float avg=exp2(sum/weight);
    float target=clamp(1.042+.261*tanh(1.66*log(.181/avg))-.06*white/weight,.77,1.29);
    float last=uStepEye.y<.5?1.:texelFetch(uPrior,ivec2(0),0).r;
    float gap=target-last;
    float alpha=1.-exp(-uStepEye.x*(gap<0.?1.92:1.04));
    value=last+alpha*gap*smoothstep(.003,.031,abs(gap));
}
