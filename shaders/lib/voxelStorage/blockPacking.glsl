#ifndef BLOCK_PACKING_GLSL
#define BLOCK_PACKING_GLSL
const uint END_GATEWAY_ID = 55498u;

uint blockLightID(uint blockID){
    return blockID&0x3fu;
}

uint blockShape(uint blockID){
    return (blockID>>6)&0xffu;
}

//block shape is 4 bits category, 4 bits subcategory
//Cat 0: hardcoded
//      0: air
//      1: Full
//Cat 1-2: stairs and slabs
//      1 is top, 2 is bottom
//      subcat is, in order, occupancy of the -- +- -+ ++ xz corners of the free half of the slab/stair
//Cat 3 is trapdoors:
//      subcat is covered face axis num
uint directedBlockages(uint block){
    uint shape = blockShape(block);
    uint ret = 0u;
    if(shape<16u)
        return bool(shape)?0x3fu:0u;
    if(shape<48u){
        //the sides. There is likely a more efficient way to do this
        ret= (uint((shape&3u)==3u)<<5)|(uint((shape&5u)==5u)<<1)
           | (uint((shape&12u)==12u)<<4)|uint((shape&10u)==10u);

        ret|=bool(shape&0x10u)?8u:4u; //top vs bottom
        return ret;
    }
    if(shape<64u){
        return (1u<<(shape&0xfu))&0x3fu;
    }
    return 0u;
}

bool blockBlocksFace(uint block, uint axis){
    return bool(directedBlockages(block)&(1u<<axis));
}

bool worldVoxBlocksFace(uint worldvox, uint axis){
    return bool(worldvox&(1u<<(axis+WORLDVOX_BLOCKAGES_SHIFT)));
}

bool blockIsTranslucent(uint blockID){
    return blockLightID(blockID)>=48u;
}

bool blockIsTransparent(uint blockID){
    return blockShape(blockID)==0u;
}

bool blockIsFullCube(uint blockID){
    return blockShape(blockID)==1u;
}

bool blockIsCutout(uint blockID){
    return bool(blockID&0x8000u);
}

uint blockLightAnimationType(uint blockID){
    blockID = blockLightID(blockID);
    if(blockID>=48) return 0;

    return blockID>=32u
        ?(((blockID&0x38u)==0x28u)?3u:4u)
        :2u;
}

const float theConversionConstant = exp2(18);
vec3 unpack5bitVec3(uint x){
//    return vec3(uvec3(x>>10,x>>5,x)&0x1fu)/32f;

    return uintBitsToFloat((uvec3(x>>10,x>>5,x)&0x1fu)+floatBitsToUint(theConversionConstant))-theConversionConstant;
}
uint pack5bitVec3(vec3 v){
    uvec3 u = uvec3(clamp(v*32f+0.5,0f,31f));
    return (u.x<<10)|(u.y<<5)|u.z;
}

uint packAabb(vec3 center, vec3 size){
    return (pack5bitVec3(center)<<15) | pack5bitVec3(size);
}

#ifdef SETUP_PASS
uvec4 getShapeAabbs(uint shape){
    uvec4 ret = uvec4(0u);

    uint subcat = shape&0xfu;
    float subsize = float(subcat)*0.03125; //in half pixels

    vec3 primaryBoxCenter = vec3(0.5);
    vec3 primaryBoxSize = vec3(0.5);

    if(shape==0u){
        return ret;
    }else if(shape==1u){
    }else if(shape<=0x2fu){//stairs/slabs
        primaryBoxCenter.y = -0.5*(shape>>4)+1.25;
        primaryBoxSize.y=0.25;

        uint numSegments = bitCount(subcat);
        float centerY = 0.5*(shape>>4)-0.25;
        vec3 secondPos = vec3(0.25,centerY,0.25);
        vec3 secondSize = vec3(0.25,0.25,0.25);

        //yes this is ugly and suboptimal but its only in setup so who cares
        bool hasTwoBlock = false;
        if((subcat&12u)==12u){
            hasTwoBlock=true;
            subcat-=12u;
            secondSize.x+=0.25;
            secondPos.x+=0.25;
        }else if((subcat&3u)==3u){
            hasTwoBlock=true;
            subcat-=3u;
            secondSize.x+=0.25;
            secondPos.x+=0.25;
            secondPos.z+=0.5;
        }else if((subcat&5u)==5u){
            hasTwoBlock=true;
            subcat-=5u;
            secondSize.z+=0.25;
            secondPos.z+=0.25;
            secondPos.x+=0.5;
        }else if((subcat&10u)==10u){
            hasTwoBlock=true;
            subcat-=10u;
            secondSize.z+=0.25;
            secondPos.z+=0.25;
        }

        if(hasTwoBlock)
            ret.y=packAabb(secondPos,secondSize);

        if(bitCount(subcat)==1){
            uint packedCorner = packAabb(vec3(
                    bool(subcat&5u)?0.75:0.25,
                    centerY,
                    bool(subcat&3u)?0.75:0.25
                ),
                vec3(0.25)
            );
            if(hasTwoBlock)
                ret.z=packedCorner;
            else
                ret.y=packedCorner;
        }

    }else if (shape<=0x3fu){ //trapdoors
        uint unsignedAxis = subcat>>1;
        primaryBoxSize[unsignedAxis]=0.09375;
        primaryBoxCenter[unsignedAxis]=bool(shape&1u)?0.90625:0.09375;
    }else if (shape<=0x4fu){ //layers
        primaryBoxCenter.y=subsize;
        primaryBoxSize.y=subsize;
    }else if (shape<=0x5fu){
        primaryBoxSize.x=primaryBoxSize.z = subsize+subsize;
    }

    ret.r=packAabb(primaryBoxCenter,primaryBoxSize);

    return ret;

}

vec3 getLightIDColor(uint lightID){
    uint packedColor = 0u;

    switch (lightID){
        //no animation
        case  1: packedColor=0x984u; break;//glowstone,redstone lamps, copper bulbs, brewing stands
        case  2: packedColor=0x985u; break;//enclosed normal fire
        case  3: packedColor=0x838u; break;//crying obby and similar
        case  4: packedColor=0x079u; break;//ominous trial vault
        case  5: packedColor=0x922u; break;//On redstone
        case  6: packedColor=0x941u; break;//Lava
        case  7: packedColor=0x589u; break;//Sea lights
        case  8: packedColor=0x498u; break;//end portal
        case  9: packedColor=0x221u; break;//light block
        case 10: packedColor=0x741u; break;//shroomlight
        case 11: packedColor=0x777u; break;//white
        case 12: packedColor=0x498u; break;//ender chest & portal frame
        case 13: packedColor=0x709u; break;//nether portal
        case 14: packedColor=0x297u; break;//sea pickle
        case 15: packedColor=0x687u; break;//enchanting table
        case 16: packedColor=0x798u; break;//firefly bush
        case 17: packedColor=0x886u; break;//froglight ochre
        case 18: packedColor=0x686u; break;//froglight verdant
        case 19: packedColor=0x757u; break;//froglight pearlescent

        //flickering
        case 32: packedColor=0x985u; break;//enclosed normal fire
        case 33: packedColor=0x079u; break;//ominous trial spawner
        case 34: packedColor=0x851u; break;//Open flame
        case 35: packedColor=0x399u; break;//Soul fire
        case 36: packedColor=0x495u; break;//Copper fire

        //pulsating
        case 40: packedColor=0x035u; break;//Inactive sculk
        case 41: packedColor=0x069u; break;//Active sculk
        case 42: packedColor=0x729u; break;//Amethyst

        //subsurface
        case 46: packedColor=0x552u; break;//Cave berries
        case 47: packedColor=0x332u; break;//Cave plants

        //translucent colors, stained glasses
        case 48: packedColor=0x777u; break;//white
        case 49: packedColor=0x864u; break;//orange
        case 50: packedColor=0x747u; break;//magenta
        case 51: packedColor=0x668u; break;//light_blue
        case 52: packedColor=0x873u; break;//yellow
        case 53: packedColor=0x584u; break;//lime
        case 54: packedColor=0x867u; break;//pink
        case 55: packedColor=0x333u; break;//gray
        case 56: packedColor=0x555u; break;//light_gray
        case 57: packedColor=0x467u; break;//cyan
        case 58: packedColor=0x648u; break;//purple
        case 59: packedColor=0x337u; break;//blue
        case 60: packedColor=0x752u; break;//brown
        case 61: packedColor=0x262u; break;//green
        case 62: packedColor=0x722u; break;//red
        case 63: packedColor=0x222u; break;//black
    }
    return vec3(uvec3(
            packedColor>>8,
            packedColor>>4,
            packedColor
    )&0xfu)/9.0;
}

layout(std430, binding = 2) writeonly buffer ssbo2 {
    vec3[64] lightColors;
    uvec4[64] AABBsets;
};

void setupLightID(uint lightID){
    lightColors[lightID] = getLightIDColor(lightID);
}

void setupShapeID(uint shape){
    AABBsets[shape] = getShapeAabbs(shape);
}

#else
layout(std430, binding = 2) readonly buffer ssbo2 {
    vec3[64] lightColors;
    uvec4[64] AABBsets;
};

uvec4 getShapeAabbs(uint shape){
    return AABBsets[shape];
}

//this is the version that other programs actually use
vec3 getLightIDColor(uint lightID){
    return lightColors[lightID];
}
#endif

vec3 getMaterialColor(uint materialID){
    return getLightIDColor(blockLightID(materialID));
}

bool isMaterialHardcodedSubsurface(uint materialID){
    return (materialID&=0x3eu)==46u;
}

uvec4 getHardcodedMaterial(uint materialID, uint blockEmission){
    float subsurface = float(isMaterialHardcodedSubsurface(materialID));
    uint emissive = 0u;
    float porosity = 0;
    if(materialID>=0){
        emissive = bool(blockLightID(materialID))?int(16.93*blockEmission):0;
    }

    return clamp(uvec4(
        0,
        0,
        (porosity>0.01)?porosity*64:64+subsurface*190.0,
        emissive
    ),0u,255u);
}

uvec4 getHardcodedMaterial(uint materialID){
    if((materialID&0xffffu)==0xffffu)
        return uvec4(0);
    return getHardcodedMaterial(materialID,bool(blockLightID(materialID))&&!isMaterialHardcodedSubsurface(materialID)?15u:0u);
}

uint packVoxelForStorage(uint blockID, uint emission){
    blockID = blockID&0xffffu;
    if(blockID==0xffffu){
        blockID = bool(emission)?
            65: //default emissive is like brewing stand
            64; //solid cube
    }

    if(blockID==960){
        blockID=64;
    }
    #if (defined ALPHATEST) || (defined SHADOW_CUTOUT)
    else{
        if(blockShape(blockID)>0)
            blockID|=0x8000u;
    }
    #endif

    uint ret = 0u;
    if(blockIsTranslucent(blockID)){
        ret=WORLDVOX_TRANSLUCENT;
    }else if(blockIsFullCube(blockID)){
        ret=WORLDVOX_OPAQUE;
    }

    return ret
    | (WORLDVOX_INITIAL_TIME<<WORLDVOX_AGE_SHIFT)
    | (directedBlockages(blockID)<<WORLDVOX_BLOCKAGES_SHIFT)
    | (emission<<WORLDVOX_EMISSION_SHIFT)
    | uint(blockID)
    ;
}


vec3 worldVoxColor(uint packedData){
    vec3 color = getLightIDColor(blockLightID(packedData));
    if(!bool(packedData&WORLDVOX_TRANSLUCENT)){
        uint emissive = (packedData>>WORLDVOX_EMISSION_SHIFT)&0xfu;
        color*=(emissive*0.06666); // 1/15
    }
    return color;
}

vec3 worldVoxColor(uint lightID, uint emission){
    return getLightIDColor(blockLightID(lightID))*(emission*0.06666);
}
#endif