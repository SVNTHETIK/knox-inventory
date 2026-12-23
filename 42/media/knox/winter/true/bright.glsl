// Separate spread from the colour of the source. A cold window should lift
// the air at the sill, while a saturated pin of red or green stays coloured.
    float luma4=dot(col,vec3(.2126,.7152,.0722));
    float high=max(col.x,max(col.y,col.z));
    float chroma=high-min(col.x,min(col.y,col.z));
    float luminous=smoothstep(.61,.95,luma4);
    float pin=smoothstep(.48,.98,high)*smoothstep(.09,.49,chroma);
    float strength=.25*luminous+.52*pin+.67*smoothstep(.87,1.52,high);
    col*=strength;
