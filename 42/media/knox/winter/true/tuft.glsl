float self=1.-(.34+.17*patchiness)*(1.-smoothstep(.00081,.00251,hair));
    vec3 comb=normalize(axis+n*.23);
    float scattering=pow(clamp(1.-abs(dot(comb,normalize(v+sky))),0.,1.),3.);
    vec3 loose=vec3(.038,.087,.164)*scattering*back+vec3(.011,.005,.003)*uWire;
    vEnergy=(vEnergy*(.42+.59*strand)*self+loose)*(.74+.54*bulk);
    vEnergy*=mix(.83,1.,smoothstep(.43,1.1,bulk));
    // 19 Dec, author. Keep the nap directional on the shaded side as well.
    float wickFacing=smoothstep(-.16,.63,dot(n,lamp));
    float skyFacing=smoothstep(-.16,.63,dot(n,sky));
    vEnergy*=.17+.48*max(wickFacing,skyFacing);
