#version 430 compatibility

const ivec3 workGroups = ivec3(4,2,1);
layout (local_size_x = 64, local_size_y = 1, local_size_z = 1) in;

#define SETUP_PASS
#include "/lib/settings.glsl"
#include "/lib/voxelStorage/blockPacking.glsl"

void main(){
    uint xNum = gl_LocalInvocationID.x+gl_WorkGroupID.x*gl_WorkGroupSize.x;
    if(gl_WorkGroupID.y==0){
        if(xNum<64)
            setupLightID(xNum);
    }else if(gl_WorkGroupID.y==1){
        if(xNum<256)
            setupShapeID(xNum);
    }
}