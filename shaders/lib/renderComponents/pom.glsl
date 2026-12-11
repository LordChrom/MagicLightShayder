#if POM_MODE==2
    const float perfectRatio = 0.375;
    const int pomSamplesPix = int(round(POM_SAMPLES*perfectRatio));
    const int pomSamplesSparse = POM_SAMPLES-pomSamplesPix;
#else
    const int pomSamplesSparse = POM_SAMPLES;
    const int pomSamplesPix = POM_SAMPLES;
#endif

const float pomDepth = 0.25*POM_DEPTH_STRENGTH;
#define POM_WRAP_THRESHOLD 0.5

#if POM_ROUNDING_RAD!=-1
    #define POM_ROUNDED_EDGES
#endif

#ifdef POM_NORMALS
ivec2 pomEdgeDif=ivec2(0);
#else
    #undef POM_ROUNDED_EDGES
#endif


#ifdef POM_NORMALS
vec3 pomNormal=vec3(0,0,1);
#endif

void pomEdge(inout vec2 tc, bool shouldWrap){
    #ifdef POM_DISCARD
    if(tc.x<0 || tc.y<0 || tc.x>=texsize.x || tc.y>=texsize.y)
    discard;
    #endif

    tc = shouldWrap?
        tc= fract(tc/texsize)*texsize:
        tc= clamp(tc,vec2(0),texsize-1e-5);
}

vec2 doPixPom(vec2 tc){
    vec2 nudge2 = texsize;
    nudge2 = intBitsToFloat(floatBitsToInt(nudge2)+1)-nudge2;
    nudge2 = intBitsToFloat(floatBitsToInt(nudge2)^(floatBitsToInt(differential)&0x80000000));
    tc+=nudge2;
    ivec2 lastTexpos = ivec2(tc);

    for(int i = 0; i<pomSamplesPix; i++){
        ivec2 texpos = ivec2(tc);

        float texdepth = 1f-texelFetch(normals,baseTexpos+texpos,0).a;
        vec2 depthTillPxEdge = (1-fract(tc*sign(differential)))/abs(differential);
        float step = min(depthTillPxEdge.x,depthTillPxEdge.y);

        #ifdef POM_NORMALS
        if(rayDepth>texdepth){
            pomEdgeDif = lastTexpos-texpos;
            break;
        }
        lastTexpos = texpos;
        #endif

        rayDepth+=step;
        if(rayDepth>=texdepth)
            break;

        tc+=step*differential+nudge2;
        pomEdge(tc,texdepth>=POM_WRAP_THRESHOLD);
    }
    return tc;
}

vec2 doSparsePom(vec2 tc){
    for(int i = 0; i<pomSamplesSparse; i++){
        float depth = 1f-texelFetch(normals,(baseTexpos+ivec2(tc)),0).a;

        if(rayDepth+1e-4>=depth){
            break;
        }

        tc += differential/pomSamplesSparse;
        #if POM_MODE==2
        vec2 c = clamp(tc,vec2(0),texsize);
        if(tc.x<0||tc.y<0||tc.x>=texsize.x||tc.y>=texsize.y){
            break;
        }
        #else
        pomEdge(tc,depth>=POM_WRAP_THRESHOLD);
        #endif
        rayDepth += 1f/pomSamplesSparse;
    }
    return tc;
}

vec2 doPom(vec2 tc){
    if(dot(differential,differential)<1e-4)
        return tc;
    vec2 initialTc = tc*atlasSize-baseTexpos;
    vec2 ret;

    #if POM_MODE==0
    ret = doSparsePom(initialTc);
    #elif POM_MODE==1
    ret= doPixPom(initialTc);
    #else
    doSparsePom(initialTc);
    float maxDepthDif = ((pomSamplesPix-2)/(ceil(abs(differential.x))+ceil(abs(differential.y))));
    rayDepth=max(0,rayDepth-maxDepthDif);
    ret = initialTc+differential*rayDepth;

    ret= doPixPom(ret);
    #endif

    ivec2 retTexpos = ivec2(ret)+baseTexpos;

    #if (defined POM_WRITE_DEPTH) || (defined POM_ROUNDED_EDGES)
    float texDepth = 1.0-texelFetch(normals,retTexpos,0).a;
    #endif

    #ifdef POM_ROUNDED_EDGES

    float texMaxSize = max(texsize.x,texsize.y);
    if(pomEdgeDif.xy!=ivec2(0)){
        pomNormal.xy=(fract(ret)-0.5)*2;
        pomNormal.z=max((1-((rayDepth-texDepth)*2*pomDepth)*texMaxSize),0);
    }else{
        pomNormal.xy=(fract(initialTc+differential*texDepth)-0.5)*2;
        float m = max(abs(pomNormal.x),abs(pomNormal.y));
        pomNormal.z=1;
    }

    float pomNeighborX = texelFetch(normals,ivec2(retTexpos.x+(pomNormal.x>0?1:-1),retTexpos.y),0).a;
    float pomNeighborY = texelFetch(normals,ivec2(retTexpos.x,retTexpos.y+(pomNormal.y>0?1:-1)),0).a;

    float pomRoundingRatio = min((float(POM_ROUNDING_RAD)/50.0)*texMaxSize,1.0);
    pomNormal=sign(pomNormal)*max(abs(pomNormal)-(1-(pomRoundingRatio)),0)/pomRoundingRatio;



    pomNeighborX=1f-pomNeighborX;
    pomNeighborY=1f-pomNeighborY;

    if(pomNeighborX<=texDepth)
        pomNormal.x=0;
    if(pomNeighborY<=texDepth)
        pomNormal.y=0;

    const float depthEdgeSize = 0.0015/(pomDepth*POM_ROUNDING_RAD);
    if(abs(pomNormal.x*pomNormal.y)>0 && pomNormal.z<1){
        float mixRate = clamp(((min(pomNeighborX,pomNeighborY)-rayDepth)+depthEdgeSize)/depthEdgeSize,0f,1f);
        pomNormal.xy=mix(vec2(pomEdgeDif),pomNormal.xy,mixRate);
    }
    #endif

    #ifdef POM_WRITE_DEPTH
    rayDepth = texDepth;
    #endif

    #ifdef POM_NORMALS
    if(length(pomEdgeDif)>1)
        pomEdgeDif=ivec2(0);
    #ifdef POM_ROUNDED_EDGES
    pomNormal = normalize(pomNormal);

    #else
    pomEdgeDif=ivec2(sign(differential))*-abs(pomEdgeDif);
    pomNormal = vec3(
        pomEdgeDif,float(pomEdgeDif==ivec2(0))
    );
    #endif

    #endif

    return (0.5+vec2(retTexpos))/atlasSize;

}