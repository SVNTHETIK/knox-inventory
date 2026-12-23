    // Keep a little window colour on the grains without tinting the plush.
    if(uNapGrain6&&result.b>result.r){
        float grey=dot(result,vec3(.2126,.7152,.0722));
        result=mix(result,vec3(grey),.82);
    }
    if(layer6>.027&&footprint<.012){
        vec2 st6=abs(normal.y)>.62?metres.xz:metres.xy;
        float seed6=tableIV(st6*137.);
        float bed6=tableIV(st6*32.);
        float flash6=smoothstep(.851,.962,seed6)*smoothstep(.48,.79,bed6);
        float tilt6=dot(reflect(-view,n),axis5.xyz)+.76*(bed6-.59);
        float glint6=flash6*smoothstep(.77,1.02,tilt6)*(1.-smoothstep(.0022,.008,footprint));
        result+=layer6*glint6*(.37*sky5.rgb+.57*min(vec3(1.),light))*occ;
    }

    // Left bay. The boards extend underneath the first window. Wrap the
    // shadow along the skirting there before fading towards the open floor.
    if(vFinish==1 && metres.x< -.67 && metres.z< -5.70 && metres.y<1.02){
        float depth23=max(0.,metres.z+7.97);
        float window23=smoothstep(-3.55,-1.47,metres.x);
        float bay23=1.-smoothstep(-1.81,-.67,metres.x);
        if(metres.y<.014 && abs(normal.y)>.75){
            float spread23=1.-smoothstep(.0,2.27,depth23);
            float contact23=1.-smoothstep(.0,.75,depth23);
            float shade23=mix(.69,.75,window23)*spread23+.16*contact23;
            result*=1.-bay23*shade23;
        }else if(depth23<.015 && abs(normal.z)>.74){
            float fill23=bay23*smoothstep(.02,.23,metres.y)*(1.-smoothstep(.43,1.02,metres.y));
            result*=1.+vec3(1.34,1.64,1.76)*fill23;
        }
    }
    // Local ceiling occlusion on the two runs and the louvres by the flag.
    if(metres.x< -4.58 && metres.y>2.21){
        if(abs(metres.x+4.755)<.153 && abs(metres.y-2.85)<.065){
            float end23=smoothstep(5.1,7.88,-metres.z);
            result*=mix(.53,.27,end23);
        }else if(metres.x< -5.84 && abs(metres.z+6.88)<.39 &&
                 abs(metres.y-2.45)<.19 && (vFinish==2 || vFinish==13)){
            result*=.41;
        }
    }

    // The drift crosses the threshold. Shade only its indoor portion,
    // including the additive sky fill and crystal glints on this surface.
    if(vFinish==10 && metres.z> -8. && metres.z< -5.32 && metres.y<.65){
        float insideBank=smoothstep(-8.,-7.83,metres.z);
        float bankDay=smoothstep(.04,.77,dim5());
        float bankReach=1.-smoothstep(.0,1.31,metres.z+7.86);
        float bankCrest=smoothstep(.018,.19,metres.y);
        float bankLight=mix(.16,.53,bankDay)+.095*bankReach+.07*bankCrest;
        result*=mix(1.,bankLight,insideBank);
    }
