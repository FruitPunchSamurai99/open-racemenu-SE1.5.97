cbuffer MatrixBuffer
{
    matrix worldMatrix;
    matrix viewMatrix;
    matrix projectionMatrix;
    float4 viewport;
};

cbuffer TransformBuffer
{
    matrix transform;
};

struct VertexInputType
{
    float4 position : POSITION;
    float2 tex : TEXCOORD0;
    float3 normal : NORMAL;
    float4 color : COLOR;
    float3 tangent : TANGENT;
    float3 bitangent : BINORMAL;
};

struct PixelInputType
{
    float4 position : SV_POSITION;
    float2 tex : TEXCOORD0;
    float3 normal : NORMAL;
    float4 color : COLOR;
    float3 tangent : TANGENT;
    float3 bitangent : BINORMAL;
};

PixelInputType LightVertexShader(VertexInputType input)
{
    PixelInputType output;
    input.position.w = 1.0f;
    output.position = mul(input.position, transform);
    output.position = mul(output.position, worldMatrix);
    output.position = mul(output.position, viewMatrix);
    output.position = mul(output.position, projectionMatrix);
    output.tex = input.tex;
    // View space: lighting follows the orbit camera, the model is always lit from the front.
    output.normal = mul(mul(input.normal, (float3x3)worldMatrix), (float3x3)viewMatrix);
    output.normal = normalize(output.normal);
    output.color = input.color;
    output.tangent = mul(mul(input.tangent, (float3x3)worldMatrix), (float3x3)viewMatrix);
    output.bitangent = mul(mul(input.bitangent, (float3x3)worldMatrix), (float3x3)viewMatrix);
    return output;
}