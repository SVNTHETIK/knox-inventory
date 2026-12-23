// Attribute 5 is the *previous* shape of the skinned mesh in the inspection.
layout(location=5) in vec3 oldPos;
out vec4 historyClip;
uniform bool uDeformed;
uniform mat4 uPrevModel, uPrevious;
uniform vec3 oldFlutter, oldPage, oldTail;
uniform vec4 oldSwag, oldSwagSide;
// @prior_sway
vec4 earlier(){
    // @prior_shape
    return uPrevious*uPrevModel*vec4(p,1.);
}
