# Terminology
- Direction - The 6 main directions along the positive or negative extents of each axis.
- Voxel - you know what a voxel is. In this project specifically, it refers to all the data associated with one voxel position
- Light Sample - a light sample stores information regarding the light entering a voxel from a particular source through a specific face
- Section - refers to a physical area of the game and all the data associated with it,
  including block voxel maps and light samples.
- Area - refers to a contiguous collection of sections.
- Zone - refers to one portion of the data in an area, mapped the entirety of the physical space,
  but not all types of data. Eg: the light samples in an area in the east direction on the first layer
- Layer - Each zone stores only one sample per voxel, so adding layers allows multiple samples in the same position and direction

By default a section is 16x16x16 voxels, and an area is 4x4x4 sections or 64x64x64 voxels, but this can be changed



# Spaces
| space | axes  | range                        | unit scale | 
|:------|:------|:-----------------------------|:-----------|
| World | mc    | inf                          | block      |
| Area  | mc    | [0,AREA_SIZE-1]              | voxel      |
| Zone  | light | [0,AREA_SIZE-1]              | voxel      |
| Mem   | mixed | xy=[0,AREA_SIZE-1],z=[0,TBD) | mixed      |

- world space is always in floats, mem space is always ints, zone and area space are usually ints
- area positions may be bundled with a 4th element representing which area number the position belongs to
- the spaces are all continuous mapping from themself to the world, except for mem space
- mem space will be shuffled around relative to area/zone space to allow the area to be moved without mass copying.
- the TBD max size of mem's z will be (AREA_SIZE)\*6\*VOX_LAYERS\*(max number of zones). depends on me figuring out a good way to resize the custom uimage3d in iris
- axes in zone space are represented as a,b,L, with L positive in the direction light travels. examples are shown in the table
- - Yes it fails to preserve handedness, no that doesnt matter here

| direction | number | a,b,L  |
|-----------|--------|--------|
| -x        | 0      | y,z,-x |
| +x        | 1      | y,z,x  |
| -y        | 2      | z,x,-y |
| +y        | 3      | z,x,y  |
| -z        | 4      | x,y,-z |
| +z        | 5      | x,y,z  |



# light types
- 0: no lighting
- 1:
- 2: steady blocklight
- 3: pulsating blocklight (like amethyst crystals)
- 4: analog flickering blocklight (like fire, trial spawners)



# Colortexes
| format  | num | purpose                      | scale | clear           | notes                            |
|---------|-----|------------------------------|-------|-----------------|----------------------------------|
|         | 0   | main output                  |       |                 |                                  |
| RGBA8   | 1   | solid albedo                 |       | y nether no sky | a<1 indicates pre-lit            |
| RGBA8_S | 2   | solid normals                |       | n? not needed?  | a unused                         |
| RGBA8   | 3   | translucent abledo           |       | Y (trans)       | a is calculated in colortex5.y   |
| RGBA8_S | 4   | translucent normals          |       | Y (trans)       | a channel tracks pre-lit         |
| RG32F   | 5   | processed depths             |       | Y (trans stuff) | different in gbuffers, see comp1 |
| RGBA16F | 6   | multiplicative lighting      | y     | n               | a holds light source hash        |
| RGBA16F | 7   | additive light               | y     |                 |                                  |
| RGBA8UI | 8   | Materials                    |       | y               |                                  |
| RG32F   | 9   | prev frame depth & brightnes |       | N               |                                  |
| RGBA16F | 10  | multiplicative accumulation. |       | N               |                                  |
| RGBA16F | 11  | additive accumulation.       |       | N               |                                  |
| RG16F   | 12  | DoF stuff                    |       |                 |                                  |
| RGBA16F | 13  | Downsampling stuff           | y     |                 |                                  |
| RGBA8   | 14  | temporary/DoF                |       |                 |                                  |
|         | 15  |                              |       |                 |                                  |
| RGBA8   | 19  | debug (optional)             | y     |                 |                                  |
|         |     |                              |       |                 |                                  |
| R32F    | sc0 | processed shadow depth       |       |                 |                                  |

# Layouts
### Block.properties
# BlockID
- 2b: unused
- 4b: shape category
- 4b: shape subcategory
- 6b: color type ID (includes color, translucency, hardcoded subsurface)

# Categories : subcategories
- 0: hardcoded
- - 0: air
- - 1: solid
- 1: top stairs/slabs
- - subcategory is -- +- -+ ++ xz corners
- 2: bottom stairs/slabs
- - same subcat as 1
- 3: Trapdoors
- - subcat 0-5: -x +x -y +y -z +z
- 4: layers
//fences, panes, walls, stairs/slabs, layers, trapdoors,
//rods, chests
//fence gates, signs, torches, pots, buttons, levers, plants, anvils, rails, banners

### Voxel map image storage layout
//
- 4: Age                      (could be separated
- 6: blockage directions
- 1: translucent              (partially redundant now)
- 1: opaque
- 4: emission intensity
- cutout
- 15: blockID

### Light sample
Attributes
- vec3 color
- vec3 lightTravel,   In zone space. the displacement from the light source voxel center to the sample's voxel center
- uint type
- uint flags          see below
- occlusion info      see below

Flags
- 7 bit unused
- 1 bit for if its in a translucent

Packing
- x is 2x7 a,b of travel, 1x6 L of travel, 1x6 unused, 1x6 light source ID
- y is 3x8 color, 1x8 flags
- z is occlusion data
- w is currently free, probably more occlusion data in the future

### Occlusion data
Attributes
- vec2 occlusionRay           ray to corner of occlusion, range [0,1], sign implicitly same as lightTravel.xy
- uint occlusionMap           quadrants in which occlusion occurs, lit if 1, bits in order of most significant to least, represent quadrants with (+,+), (-,+), (+,-), (-,-) signs for a and b, multiplied by signs of lightTravel.xy.
- float occlusionHitDistance  distance from the light source to the source of occlusion, for penumbra sharpness

Packing
- 2x8 occlusion ray (b then a), 1x6 unused, 1x6 occlusion hit distance, 4x1 occlusion map

# Programs
### those marked with a * have significant non-stub code in the composite.csh or .fsh file

### setup & begin
- currently unused
### shadowcomp
- 1*: covers the gaps in cascaded shadows caused by geometry that straddles the border
### prepare
- 0 : voxel map cleaner & expirer
- 1 : recently changed section checking (unused)
- 2 : voxel map downsampler
- 3 : flood shadow seam filler
- 10-17: flood shadow lighting
- 20: basic floodfill lighter & filler
- 30: light list seam filler for swrt
- 31: light list manager for swrt
### deferred
- unused
### composite
- 1 *: finishes cleaning up the mess with translucent/opaque entities
- 8  : swrt sun ray intersection (optional)
- 9  : swrt block ray intersection (optional)
- 10 : main lighting for solid terrain
- 12 : volumetric fog
- 17-19: hq fog blur & (bad) bloom
- 20*: cheap fog blur
- 25 : reflections if not subject to blur
- 30 : taa accumulation
- 50 : combination of lighting with terrain
- 84*: DoF setup
- 85*: (csh) Dof main work,
- 85*: (fsh) DoF combination
- 90-95: Old DoF, probably can remove once new DoF is polished
- 98: swrt ray debug
- 99*: Debug views

# General TODO List
### Needs fixing
- materials for solid translucents
- POM on non-square surfaces
- voxelizing end gates
- subsurface on lava
- other subsurface edge cases (directly contacting light source)
- shadowmap light leak underground (esp for subsurface)

### Needs Improvement
- proper system for unlit translucents (beacon beam
- secondary tanslucent hits in SSR
- TAA performance
- resolution scaling DoF

### Necessary additions
- water waves
- multiple occlusion indicators per sample
- ambient light
- Merge adjacent unoccluded lights of same type
- underwater & underlava fog
- biome colored fog
- bloom
- make voxel map a lower bit size
- halftones
- sky stuff & clouds
- POM mip levels

### Potential additions
- more efficient memory scaling for advanced voxel system
- yet another lighting mode
- better accounting for translucents hit on the way to solid terrain in SSR

### Debug Views
- <100 are buffers
- 100 is nothing
- 101 is dither
- 102 kkinda shows where pixels are
- 103 is SSAO via ct19
- 104 is something pom related and broken i think
- 105 is unused
- 106 also maybe pom related and broken?
- 107 is swrt primary ray
- 108 is swrt ray hit tex
- 200 is taa spatiality scaled up and slowed
- 201 is taa rejection
- 202 is taa spatiality in practice
- 203 is raw shadowtex0
- 204 is shadowcolor0 (probably to be removed?)
