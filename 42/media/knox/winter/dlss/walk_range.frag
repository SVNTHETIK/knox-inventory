#version 330 core
// Median of a small patch. Ignore isolated gaps between threads or flakes.
out float result;
uniform sampler2D uDepth, uPrevious;
uniform vec2 uRange, uShift, uPixel;
uniform float uEase;
void main(){
    float d[9];
    vec2 spread=max(uPixel,vec2(.009*uPixel.x/uPixel.y,.009));
    for(int i=0;i<9;i++){
        vec2 uv=vec2(.5)+vec2(i%3-1,i/3-1)*spread+uShift;
        d[i]=mix(uRange.x,uRange.y,textureLod(uDepth,uv,0).r);
        for(int j=i;j>0;j--){
            if(d[j]>=d[j-1])break;
            float t=d[j];d[j]=d[j-1];d[j-1]=t;
        }
    }
    float target=clamp(d[4],.045,5.);
    if(uEase>=1.){ result=target;return; }
    float last=texelFetch(uPrevious,ivec2(0),0).r;
    float blend=smoothstep(.002,.014,abs(last-target)/max(last,.3));
    result=mix(last,target,uEase*blend);
}
