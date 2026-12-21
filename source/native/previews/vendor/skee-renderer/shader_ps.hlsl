// Native Skyrim material color equations, independently expressed here.
// See docs/PRESET_PREVIEWS.md for evidence and scope.
Texture2D diffuse : register(t0);
Texture2D normal : register(t1);
Texture2D specular : register(t2);
Texture2D detail : register(t3);
Texture2D tintMask : register(t4);
SamplerState Sampler;
cbuffer MaterialBuffer : register(b0) {
    float4 wireColor; float4 tintColor;
    bool hasNormal; bool hasSpecular; bool hasDetail; bool hasTintMask;
    float alphaThreshold; bool alphaBlended; float opacity; int feature;
    bool modelSpaceNormals;
};
struct PixelInputType {
    float4 position : SV_POSITION; float2 tex : TEXCOORD0;
    float3 normal : NORMAL; float4 color : COLOR;
    float3 tangent : TANGENT; float3 bitangent : BINORMAL;
};
float3 skinColor(float3 base, float3 tint) {
    return base*base + 2*base*(1-base)*tint;
}
// Engine normal-map conventions (BSLightingShader): tangent-space maps decode
// rgb*2-1 into T*x + B*y + N*z; model-space (_msn) maps decode rgb.xzy*2-1 and
// rotate by the skinning matrix, whose axes the vertices carry as T, B, T x B.
float3 surfaceNormal(PixelInputType input, bool front) {
    float3 n = normalize(input.normal);
    if(hasNormal) {
        float3 s = normal.Sample(Sampler, input.tex).rgb;
        if(modelSpaceNormals) {
            s = s.xzy*2-1;
            float3 t = normalize(input.tangent), b = normalize(input.bitangent);
            n = normalize(t*s.x + b*s.y + cross(t,b)*s.z);
        } else {
            s = s*2-1;
            float3 t = input.tangent - n*dot(n,input.tangent);
            float3 b = input.bitangent - n*dot(n,input.bitangent);
            if(dot(t,t) > 1e-8 && dot(b,b) > 1e-8) n = normalize(normalize(t)*s.x + normalize(b)*s.y + n*s.z);
        }
    }
    return front ? n : -n;
}
// Soft studio light in view space (camera looks down -Z, +Y up): a key from
// the upper left, a weak fill from the right, ambient so shadows stay readable.
float studioRaw(float3 n) {
    float key = saturate(dot(n, normalize(float3(-0.45, 0.55, 0.7))));
    float fill = saturate(dot(n, normalize(float3(0.6, -0.1, 0.8))));
    return 0.38 + 0.62*key + 0.18*fill;
}
// A surface facing the camera keeps its unlit texture colour exactly.
float studioLight(float3 n) {
    return studioRaw(n) / studioRaw(float3(0, 0, 1));
}
float4 LightPixelShader(PixelInputType input, bool front : SV_IsFrontFace) : SV_TARGET {
    float4 sampled = diffuse.Sample(Sampler, input.tex);
    // the engine tests texture alpha times vertex alpha
    float alpha = sampled.a * saturate(input.color.a);
    if(alpha < alphaThreshold) discard;
    float3 color = sampled.rgb;
    if(feature == 4 && hasTintMask) {
        color = skinColor(color, tintMask.Sample(Sampler,input.tex).rgb);
        if(hasDetail) color *= detail.Sample(Sampler,input.tex).rgb * (255.0/64.0) + float3(1.0/64.0,0,1.0/64.0);
    } else if(feature == 5) {
        color = skinColor(color,tintColor.rgb) * float3(1.01171875,0.99609375,1.01171875);
    }
    if(feature == 6) {
        // Hair vertex green is the tint weight. SKEE already supplies 2x RGB;
        // using it as an overlay blend bleaches away strand detail.
        color *= lerp(float3(1,1,1),tintColor.rgb,saturate(input.color.g));
    } else color *= input.color.rgb;
    color *= studioLight(surfaceNormal(input, front));
    float coverage = alphaBlended ? alpha * saturate(opacity) : 1;
    return float4(color,coverage);
}
