#pragma once

#include "PackedSculptMesh.h"

#include <array>
#include <functional>
#include <string>

namespace openrm::presets
{
	// kVertexAlpha / kVertexColors
	inline constexpr std::uint64_t VERTEX_ALPHA_FLAG = 1ull << 3;
	inline constexpr std::uint64_t VERTEX_COLORS_FLAG = 1ull << 37;
	using PresetTextureLoader = std::function<Microsoft::WRL::ComPtr<ID3D11ShaderResourceView>(const std::string&)>;

	struct PresetMeshSnapshot
	{
		openrm::cdx::CDXMeshData       mesh;
		std::vector<std::uint8_t>      vertices;
		std::vector<DirectX::XMFLOAT4> positions;
		std::vector<SculptBone>        bones;
		DirectX::XMFLOAT4X4            world{};
		std::uint64_t                  descriptor{ 0 };
		std::uint64_t                  flags{ 0 };
		unsigned                       count{ 0 };
		bool                           skinned{ false };
		std::array<std::string, 5>     texturePaths;
		std::string                    name;

		openrm::cdx::CDXMeshData Decode(const PresetTextureLoader& a_load = {}) &&
		{
			if (a_load) {
				for (unsigned i = 0; i < texturePaths.size(); ++i) {
					if (texturePaths[i].empty()) {
						continue;
					}
					if (auto view = a_load(texturePaths[i])) {
						mesh.material.textures[i] = std::move(view);
					}
				}
			}
			CapturePackedSculptMesh(mesh, vertices, count, descriptor, positions, bones, skinned, world);
			for (auto& v : mesh.vertices) {
				if (!(flags & VERTEX_COLORS_FLAG)) {
					v.color.x = v.color.y = v.color.z = 1;
				}
				if (!(flags & VERTEX_ALPHA_FLAG)) {
					v.color.w = 1;
				}
			}
			return std::move(mesh);
		}
	};
}
