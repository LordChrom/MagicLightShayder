const uint signBit = 0x80000000u;

float minDepthTillChange(vec2 value, vec2 differential){
    value = uintBitsToFloat(floatBitsToUint(value)^(floatBitsToUint(differential)&signBit));
    value = fract(-value)/abs(differential);
    return min(value.x,value.y);
}

float minDepthTillChange(vec3 value, vec3 differential){
    value = uintBitsToFloat(floatBitsToUint(value)^(floatBitsToUint(differential)&signBit));
    value = (1f-fract(value))/abs(differential);
    return min(min(value.x,value.y),value.z);
}


vec4 swrt_hitpos = vec4(0); //a is depth
vec4 swrt_dir = vec4(0);    //a is depth increment for next block
uint swrt_translucency = 0u;
uint swrt_voxel = 0u;
ivec3 swrt_ivoxpos = ivec3(0);

vec2 swrt_tc = vec2(0);
uint swrt_tcAxis = 0u;

bool aabbHit(vec3 center, vec3 size){
    vec3 offsetFromCenter = swrt_hitpos.xyz-vec3(swrt_ivoxpos)-center;
    vec3 depthsToIntersect = -size/abs(swrt_dir.xyz) - offsetFromCenter/swrt_dir.xyz;

    float maxd = max(max(depthsToIntersect.x,depthsToIntersect.y),depthsToIntersect.z);

    vec3 intersectPos = (offsetFromCenter+swrt_dir.xyz*maxd)/size;
    float margin = 1.0001;
    if(abs(intersectPos.x)>margin || abs(intersectPos.y)>margin || abs(intersectPos.z)>margin){
        return false;
    }

    swrt_tc=intersectPos.xy;
    swrt_tcAxis = 2u;
    if(maxd!=depthsToIntersect.z){
        swrt_tc = (maxd==depthsToIntersect.x)? intersectPos.yz : intersectPos.zx;
        swrt_tcAxis = (maxd==depthsToIntersect.x)?0u:1u;
    }


    return true;
}

#ifdef SWRT_TEXTURED
uniform sampler2D blockAtlas;
vec4 swrtTextureSample(){
    uint axis = swrt_tcAxis;
    axis = (axis<<1)+uint(swrt_dir[axis]<0);

    vec4 texData = imageLoad(texWorldVox,ivec3(swrt_ivoxpos.x,swrt_ivoxpos.y*6+axis,swrt_ivoxpos.z));

    if(texData.xy==vec2(0))
        return vec4(0);
    texData.zw-=0.25;

    vec2 tc = swrt_tc*0.5;
    if(texData.w>0.25){
        texData.w-=0.5;
        tc=tc.yx;
    }

    tc=clamp(tc,-0.49,0.49);
    texData.xy+=texData.zw*tc;
    return texelFetch(blockAtlas,ivec2(texData.xy*textureSize(blockAtlas,0)),0);
}
#endif



bool rayHitsShapedBlock(){
    uint shape = blockShape(swrt_voxel);


    uint subcat = shape&0xfu;
    float subsize = float(subcat)*0.03125; //in half pixels

    vec3 aabbC = vec3(0.5);
    vec3 aabbS = vec3(0.5);
    uint aabbCount = 1u;

    if(shape==0u){
        aabbCount=0u;
    }else if(shape==1u){
    }else if(shape<=0x2fu){//stairs/slabs
        aabbC.y = -0.5*(shape>>4)+1.25;
        aabbS.y=0.25;
        aabbCount=2u;

        vec3 samplePos=fract(swrt_hitpos.xyz);
        vec3 postPos = samplePos+swrt_dir.xyz*swrt_dir.a;

        vec2 halfwayChange = samplePos.xz + swrt_dir.xz*(minDepthTillChange(samplePos.xyz,swrt_dir.xyz)*0.5);
        uint corners = 1u << (uint(halfwayChange.x<0.5)+2*uint(halfwayChange.y<0.5));
        corners |= 1u << (uint(samplePos.x<0.5)+2*uint(samplePos.z<0.5));
        corners |= 1u << (uint(postPos.x<0.5)+2*uint(postPos.z<0.5));

        if(bool(shape&corners))
            return true;
    }else if (shape<=0x3fu){ //trapdoors
        uint unsignedAxis = subcat>>1;
        aabbS[unsignedAxis]=0.09375;
        aabbC[unsignedAxis]=bool(shape&1u)?0.90625:0.09375;
    }else if (shape<=0x4fu){ //layers
        aabbC.y=subsize;
        aabbS.y=subsize;
    }else if (shape<=0x5fu){
        aabbS.x=aabbS.z = subsize+subsize;
    }
    if(aabbCount==0u)
        return false;

    if(aabbHit(aabbC,aabbS))
        return true;

    return false;
}


//TODO better coherence on this, do it in batches
bool anyHit(){
    uint shape = blockShape(swrt_voxel);

#ifdef SWRT_SHAPED_BLOCKS
    if(shape<1){
        if(!blockIsCutout(swrt_voxel))
            return shape==1;
    }else if(!rayHitsShapedBlock())
        return false;

    #ifdef SWRT_CUTOUT_TRACE
    if(!blockIsCutout(swrt_voxel))
        return true;
    vec4 tex = swrtTextureSample();
    return tex.a>=0.875;
    #else
    return true;
    #endif
#else
    return shape>0;
#endif
}


uniform usampler3D baseWorldVoxSampler;

float traceRay(vec3 worldPos, vec3 worldDirToLight){
    swrt_dir.xyz=normalize(worldDirToLight);
    swrt_hitpos.xyz= fract(worldPos/VOXELIZATION_SIZE +0.5)*VOXELIZATION_SIZE;

    const float maxPrecision = intBitsToFloat(floatBitsToInt(float(VOXELIZATION_SIZE))+1)-VOXELIZATION_SIZE;
    float maxTraceDepth = length(worldDirToLight)-minDepthTillChange(swrt_hitpos.xyz+worldDirToLight,-swrt_dir.xyz);
    maxTraceDepth-=1f/2048f;

    swrt_hitpos.a = 0f;
    vec3 nudge3 = maxPrecision*sign(swrt_dir.xyz);
    int i=0;
    for(i=0;i<swrtMaxSteps && swrt_hitpos.a<maxTraceDepth;i++){
        swrt_ivoxpos = ivec3(swrt_hitpos.xyz);
        swrt_voxel = texelFetch(baseWorldVoxSampler,swrt_ivoxpos,0).x;

        swrt_dir.a=minDepthTillChange(swrt_hitpos.xyz,swrt_dir.xyz);
        swrt_tc = vec2(0);

        if(swrt_voxel>0){
            if(anyHit()){
                if(!blockIsTranslucent(swrt_voxel))
                    break;
                #if SWRT_TRANSLUCENCY>0
                swrt_translucency = (swrt_translucency<<6) | blockLightID(swrt_voxel);
                #endif
            }
        }

        swrt_hitpos+= vec4(swrt_dir.a*swrt_dir.xyz,swrt_dir.a);
        swrt_hitpos.xyz=mod(swrt_hitpos.xyz+nudge3,VOXELIZATION_SIZE);
    }

    if(swrt_hitpos.a>=maxTraceDepth || i>=swrtMaxSteps)
        return -1;
    if(swrt_hitpos.a+swrt_dir.a>=maxTraceDepth && (blockShape(swrt_voxel)==1u) && bool(swrt_voxel&WORLDVOX_EMISSION_MASK))
        return -1;
    return swrt_hitpos.a;
}

vec3 unpackSwrtTranslucency(){
    vec3 transColor = vec3(1f);
    for(int i=0;(i<SWRT_TRANSLUCENCY)&&bool(swrt_translucency);i++){
        transColor*= getLightIDColor(swrt_translucency&0x3fu);
        swrt_translucency>>=6;
    }
    return transColor;
}