#version 330 core
// Four distributions of blocker height. Mip integration happens AFTER classification:
// a thin scissor blade cannot reappear several times as it did with discrete offset taps.
uniform sampler2D uHeight;
out vec4 fragColor;
void main(){
    ivec2 at=ivec2(gl_FragCoord.xy);
    float h=texelFetch(uHeight,at,0).x;
    if(h>=.9999){fragColor=vec4(0.);return;}
    float scale=at.y<1024?.344:at.x<1536?.72:at.y<1792?.32:at.y<2160?.40:at.x<2304?.138:.344;
    vec4 depths=vec4(.0035,.017,.062,.191);
    if(at.y>=1024 && at.x<1536)depths*=3.1;
    fragColor=exp(-(h*scale)/depths);
}
