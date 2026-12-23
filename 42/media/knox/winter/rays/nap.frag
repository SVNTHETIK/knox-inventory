#version 330 core
in vec2 vStroke;
flat in vec2 vUv;
flat in vec3 vEnergy;
flat in float vOpacity;
uniform sampler2D uPaint;
out vec4 fragColor;
void main(){
    vec4 tex=textureLod(uPaint,vUv,.8);
    float over=(1.-vStroke.x*vStroke.x)*(1.-vStroke.y*.71);
    float alpha=vOpacity*max(0.,over)*tex.a;
    vec3 colour=mix(tex.rgb,sqrt(tex.rgb),.36)*vEnergy*(.65+.35*vStroke.y);
    fragColor=vec4(colour,alpha);
}
