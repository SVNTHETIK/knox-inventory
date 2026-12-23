// Effective index along the cylinder integrates a thinner air gap in
        // the neck. The outer wall is explicitly traversed in the image shader.
        float wav=.5*sin(lateral*8.6+21.*h)+.36*cos(71.*h+5.9*lateral);
        float indexOffset=(rnd(grid+vec2(4.,7.))-.5)*.021;
        float density=mix(1.399,1.093,smoothstep(.148,.162,h))+.013*wav+indexOffset;
        face=normalize(face+axis*(.021*wav+.085*(1.-smoothstep(.006,.026,h))));
