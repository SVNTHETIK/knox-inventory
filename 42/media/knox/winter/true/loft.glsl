// A subset of the low particles settle around the sill. The propagating front
    // raises and scatters them while the rest continue to turn in the light.
    if(id<420.)p=(vec3(1.38,.014,-7.97)+vec3(3.46,.096,4.52)*uvw)/1.22;
    vec3 jet=windIV(p*1.22);
    float loft=smoothstep(.03,.58,length(jet));
    float flutter=.5+.5*sin(5.2*uTime+id*.243);
    p+=jet*(.44+.79*base.x)+vec3(.12*flutter,.19+.57*flutter,.25)*loft;
    if(id<420.&&loft<.09){gl_Position=vec4(2.,2.,2.,1.);return;}
