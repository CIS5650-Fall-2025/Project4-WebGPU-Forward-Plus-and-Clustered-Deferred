// Toon fragment shader.
@group(${bindGroup_scene}) @binding(0) var<uniform> cameraUnif: CameraUniforms;
@group(${bindGroup_scene}) @binding(1) var<storage, read> lightSet: LightSet;
@group(${bindGroup_scene}) @binding(2) var<storage, read> clusterSet: ClusterSet;

// Textures.
@group(${bindGroup_textures}) @binding(0) var posTex: texture_2d<f32>;
@group(${bindGroup_textures}) @binding(1) var albedoTex: texture_2d<f32>;
@group(${bindGroup_textures}) @binding(2) var normalTex: texture_2d<f32>;

fn calculateEdge(index: vec2i, normal: vec3f) -> f32 {

    let offsets = array<vec2i, 9>(
        vec2i(-1, -1), vec2i(0, -1), vec2i(1, -1),
        vec2i(-1, 0), vec2i(0,  0), vec2i(1, 0),
        vec2i(-1, 1), vec2i(0, 1), vec2i(1, 1)
    );

    let kernelX = array<f32, 9>(
        -1.0, 0.0, 1.0,
        -2.0, 0.0, 2.0,
        -1.0, 0.0, 1.0
    );

    let kernelY = array<f32, 9>(
        -1.0, -2.0, -1.0,
         0.0,  0.0,  0.0,
         1.0,  2.0,  1.0
    );
    var gx = vec3f(0.0);
    var gy = vec3f(0.0);

    // compare normal to neighbors
    for (var i = 0; i < 9; i++) {
        let samples = textureLoad(normalTex, index + offsets[i], 0).xyz;

        gx += samples * kernelX[i];
        gy += samples * kernelY[i];
    }

    let edgeMag = length(gx) + length(gy);

    // set edge thickness
    return step(1.0, edgeMag);
}

@fragment
fn main(@builtin(position) fragPos: vec4f) -> @location(0) vec4f
{
    let index = vec2i(floor(fragPos.xy));

    let worldPos = textureLoad(posTex, index, 0).xyz;
    let albedo = textureLoad(albedoTex, index, 0);
    let normal = textureLoad(normalTex, index, 0).xyz;

    // Determine which cluster holds the current fragment.
    let clusterDimsU : vec3<u32> = vec3<u32>(${clusterDims[0]}, ${clusterDims[1]}, ${clusterDims[2]});
    // Transform to view space:
    let viewPosIn = cameraUnif.viewMat * vec4f(worldPos, 1.0);
    let viewProjPosIn = cameraUnif.viewProjMat * vec4f(worldPos, 1.0);

    let ndcX = (viewProjPosIn.x / viewProjPosIn.w) * 0.5 + 0.5;
    let ndcY = (viewProjPosIn.y / viewProjPosIn.w) * 0.5 + 0.5;
    let clusterX = u32(clamp(floor(ndcX * f32(clusterDimsU.x)), 0.0, f32(clusterDimsU.x - 1u)));
    let clusterY = u32(clamp(floor(ndcY * f32(clusterDimsU.y)), 0.0, f32(clusterDimsU.y - 1u)));

    let logDepth = log(cameraUnif.nearFarClip[1] / cameraUnif.nearFarClip[0]);
    let zSliceF = clamp(floor(log(-viewPosIn.z / cameraUnif.nearFarClip[0]) / logDepth * f32(clusterDimsU.z)), 0.0, f32(clusterDimsU.z - 1u));
    let clusterZ = u32(zSliceF);

    let clusterIdx: u32 = clusterX + clusterY * clusterDimsU.x + clusterZ * clusterDimsU.x * clusterDimsU.y;
    
    // Get current cluster from calculated clusterIdx.
    let currCluster = clusterSet.clusters[clusterIdx];
    let currNumLights = currCluster.numLights;

    // Initialise light contrib variable.
    var totalLightContrib = vec3f(0, 0, 0);

    // For each light in cluster:
    for (var i = 0u; i < currNumLights; i++) {
        // Access the light's properties using its index.
        let lightIdx = currCluster.lights[i];
        let light = lightSet.lights[lightIdx];
        // Calculate the contribution of the light based on its position, the fragment’s position, and the surface normal.
        totalLightContrib += calculateLightContrib(light, worldPos, normal);
        // Add the calculated contribution to the total light accumulation.
    }

    var accum = albedo.rgb * totalLightContrib;

    // TODO: add toon shading here.
    let toonLevels : u32 = 3u; // Controls number of gradiations for toon shader.
    let levels = f32(max(toonLevels, 2u));
    accum = floor(accum * levels) / (levels - 1.0);

    // TODO: add outlines here.
    let edge = calculateEdge(index, normal);

    // if edge detected, return black for the outline
    if (edge > 0.0) {
        // small offsets for RGB channels
        let texDims : vec2<u32> = textureDimensions(albedoTex);
        let maxCoord = texDims - vec2<u32>(1,1);

        let r = textureLoad(albedoTex, vec2<u32>(clamp(u32(index.x) - 1u, 0u, maxCoord.x), u32(index.y)), 0).r;
        let g = textureLoad(albedoTex, vec2<u32>(clamp(u32(index.x) + 1u, 0u, maxCoord.x), u32(index.y)), 0).g;
        let b = textureLoad(albedoTex, vec2<u32>(u32(index.x), clamp(u32(index.y)+1u, 0u, maxCoord.y)), 0).b;

        return vec4f(r, g, b, 1.0);
    } 

    let edgeStrength = clamp(edge * 2.0, 0.0, 1.0);
    if (edgeStrength > 0.0) {
        let tint = vec3f(0.1, 0.2, 0.3); 
        return vec4f(accum * (1.0 - edgeStrength) + tint * edgeStrength, 1.0);
    }

    // Multiply the fragment’s diffuse color by the accumulated light contribution.
    var finalColor = accum;

    return vec4f(finalColor, 1.0);
}
