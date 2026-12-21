#include "PresetCapture.h"
#include "PackedSculptMesh.h"
#include "PresetFraming.h"
#include "PresetSurface.h"
#include "RendererLock.h"
#include "TextUtil.h"

#include <DirectXPackedVector.h>
#include <bit>
#include <cstring>
#include <utility>

namespace openrm::presets
{
	namespace
	{
		using ShaderFlag = RE::BSShaderProperty::EShaderPropertyFlag;
		static_assert(static_cast<std::uint32_t>(RE::BSShaderMaterial::Feature::kFaceGen) == FACE_TINT_FEATURE);
		static_assert(static_cast<std::uint32_t>(RE::BSShaderMaterial::Feature::kFaceGenRGBTint) == SKIN_TINT_FEATURE);
		static_assert(std::to_underlying(ShaderFlag::kVertexAlpha) == VERTEX_ALPHA_FLAG);
		static_assert(std::to_underlying(ShaderFlag::kVertexColors) == VERTEX_COLORS_FLAG);

		bool has_flag(const RE::BSLightingShaderProperty& a_property, ShaderFlag a_flag)
		{
			return (a_property.flags.underlying() & std::to_underlying(a_flag)) != 0;
		}

		DirectX::XMFLOAT4X4 matrix(const RE::NiTransform& a_transform)
		{
			// column vectors to row vectors
			const auto& m = a_transform.rotate.entry;
			const auto  s = a_transform.scale;
			const auto  p = a_transform.translate;
			return { m[0][0] * s, m[1][0] * s, m[2][0] * s, 0, m[0][1] * s, m[1][1] * s, m[2][1] * s, 0,
				m[0][2] * s, m[1][2] * s, m[2][2] * s, 0, p.x, p.y, p.z, 1 };
		}

		Microsoft::WRL::ComPtr<ID3D11ShaderResourceView> texture(RE::NiSourceTexture* a_source)
		{
			if (!a_source) {
				return {};
			}
			const auto data = a_source->rendererTexture;
			return data ? reinterpret_cast<ID3D11ShaderResourceView*>(data->resourceView) : nullptr;
		}

		std::string texture_path(RE::NiSourceTexture* a_source, RE::BSTextureSet* a_set, RE::BSTextureSet::Texture a_slot)
		{
			std::string path = a_source && a_source->name.c_str() ? a_source->name.c_str() : "";
			if (path.empty() && a_set) {
				const auto named = a_set->GetTexturePath(a_slot);
				if (named) {
					path = named;
				}
			}
			return openrm::text::asset_path(path, "textures\\");
		}

		openrm::cdx::CDXMaterial material(RE::BSTriShape* a_shape, std::array<std::string, 5>& a_paths)
		{
			auto&      data = a_shape->GetGeometryRuntimeData();
			const auto property = netimmerse_cast<RE::BSLightingShaderProperty*>(data.shaderProperty.get());
			if (!property || !property->material) {
				throw std::runtime_error("Unsupported preset material on " + std::string(a_shape->name.c_str()));
			}
			const auto               mat = static_cast<RE::BSLightingShaderMaterialBase*>(property->material);
			const auto               set = mat->textureSet.get();
			openrm::cdx::CDXMaterial result;
			a_paths[0] = texture_path(mat->diffuseTexture.get(), set, RE::BSTextureSet::Texture::kDiffuse);
			a_paths[1] = texture_path(mat->normalTexture.get(), set, RE::BSTextureSet::Texture::kNormal);
			result.textures[0] = texture(mat->diffuseTexture.get());
			result.modelSpaceNormals = has_flag(*property, ShaderFlag::kModelSpaceNormals);
			if (a_paths[0].empty() && !result.textures[0]) {
				throw std::runtime_error("Preset diffuse texture not ready: " + std::string(a_shape->name.c_str()));
			}
			result.doubleSided = has_flag(*property, ShaderFlag::kTwoSided);
			result.feature = static_cast<int>(mat->GetFeature());
			result.opacity = std::isfinite(mat->materialAlpha) ? std::clamp(mat->materialAlpha, 0.0f, 1.0f) : 1.0f;
			result.decal = has_flag(*property, ShaderFlag::kDecal) || has_flag(*property, ShaderFlag::kDynamicDecal);
			if (data.alphaProperty) {
				result.alphaFlags = data.alphaProperty->alphaFlags;
				result.alphaThreshold = data.alphaProperty->alphaThreshold;
			}
			auto tint = [&](const RE::NiColor& a_color) { result.tintColor = { a_color.red, a_color.green, a_color.blue, 1 }; };
			switch (mat->GetFeature()) {
			case RE::BSShaderMaterial::Feature::kFaceGen:
				a_paths[3] = texture_path(static_cast<RE::BSLightingShaderMaterialFacegen*>(mat)->detailTexture.get(), nullptr, RE::BSTextureSet::Texture::kDetailMap);
				a_paths[4] = texture_path(static_cast<RE::BSLightingShaderMaterialFacegen*>(mat)->tintTexture.get(), nullptr, RE::BSTextureSet::Texture::kDetailMap);
				break;
			case RE::BSShaderMaterial::Feature::kFaceGenRGBTint:
				tint(static_cast<RE::BSLightingShaderMaterialFacegenTint*>(mat)->tintColor);
				break;
			case RE::BSShaderMaterial::Feature::kHairTint:
				tint(static_cast<RE::BSLightingShaderMaterialHairTint*>(mat)->tintColor);
				break;
			default:
				break;
			}
			return result;
		}

		PresetMeshSnapshot snapshot(RE::BSTriShape* a_shape, bool a_faceGenBranch)
		{
			auto&      geometry = a_shape->GetGeometryRuntimeData();
			auto&      counts = a_shape->GetTrishapeRuntimeData();
			const auto skin = geometry.skinInstance.get();
			const auto partition = skin ? skin->skinPartition.get() : nullptr;
			auto       buffer = geometry.rendererData;
			if (partition && partition->numPartitions && partition->partitions.data()) {
				buffer = partition->partitions[0].buffData;
			}
			const unsigned count = counts.vertexCount ? counts.vertexCount : (partition ? partition->vertexCount : 0);
			if (!buffer || !buffer->rawVertexData || !count || count > 65536) {
				throw std::runtime_error("Preset vertex data unavailable: " + std::string(a_shape->name.c_str()));
			}
			const auto         desc = std::bit_cast<std::uint64_t>(buffer->vertexDesc);
			const auto         stride = PackedSculptStride(desc);
			PresetMeshSnapshot out;
			auto&              mesh = out.mesh;
			mesh.material = material(a_shape, out.texturePaths);
			const auto lighting = netimmerse_cast<RE::BSLightingShaderProperty*>(geometry.shaderProperty.get());
			const auto feature = lighting->material->GetFeature();
			mesh.portrait = PortraitSurface(a_faceGenBranch, static_cast<std::uint32_t>(feature));
			if (partition) {
				if (!partition->numPartitions || partition->numPartitions > 512 || !partition->partitions.data()) {
					throw std::runtime_error("Invalid preset skin partitions");
				}
				for (unsigned p = 0; p < partition->numPartitions; ++p) {
					const auto& part = partition->partitions[p];
					if (part.strips || (!part.triList && part.triangles)) {
						throw std::runtime_error("Unsupported preset skin triangles");
					}
					if (mesh.indices.size() + part.triangles * 3u > 6000000) {
						throw std::runtime_error("Preset triangle budget exceeded");
					}
					if (part.triangles) {
						mesh.indices.insert(mesh.indices.end(), part.triList, part.triList + part.triangles * 3u);
					}
				}
			} else {
				if (!buffer->rawIndexData || !counts.triangleCount) {
					throw std::runtime_error("Preset triangle data unavailable");
				}
				mesh.indices.assign(buffer->rawIndexData, buffer->rawIndexData + counts.triangleCount * 3u);
			}
			std::vector<SculptBone> bones;
			unsigned                worldTransforms = 0;
			unsigned                nodeTransforms = 0;
			unsigned                unbound = 0;
			if (skin) {
				CriticalSectionLock lock(skin->lock);
				if (!skin->skinData || !skin->skinData->GetBoneCount() || skin->skinData->GetBoneCount() > 256) {
					throw std::runtime_error("Preset skeleton unavailable");
				}
				bones.resize(skin->skinData->GetBoneCount());
				for (unsigned b = 0; b < skin->skinData->GetBoneCount(); ++b) {
					// unused bones can be null
					auto transform = skin->boneWorldTransforms ? skin->boneWorldTransforms[b] : nullptr;
					if (transform) {
						++worldTransforms;
					} else if (skin->bones && skin->bones[b]) {
						transform = &skin->bones[b]->world;
						++nodeTransforms;
					} else {
						++unbound;
						continue;
					}
					bones[b] = matrix(*transform * skin->skinData->GetBoneDataSkinToBone(b));
				}
			}
			std::vector<DirectX::XMFLOAT4> dynamicPositions;
			if (const auto dynamic = a_shape->AsDynamicTriShape()) {
				auto&               data = dynamic->GetDynamicTrishapeRuntimeData();
				RE::BSSpinLockGuard lock(data.lock);
				if (!data.dynamicData || data.dataSize < count * sizeof(DirectX::XMFLOAT4)) {
					throw std::runtime_error("Preset morph data not ready");
				}
				const auto first = static_cast<const DirectX::XMFLOAT4*>(data.dynamicData);
				dynamicPositions.assign(first, first + count);
			}
			out.vertices.assign(buffer->rawVertexData, buffer->rawVertexData + static_cast<std::size_t>(count) * stride);
			out.positions = std::move(dynamicPositions);
			out.bones = std::move(bones);
			out.count = count;
			out.descriptor = desc;
			out.skinned = skin != nullptr;
			out.world = matrix(a_shape->world);
			out.flags = lighting->flags.underlying();
			out.name = a_shape->name.c_str() ? a_shape->name.c_str() : "";
			{
				const auto& c = mesh.material.tintColor;
				const auto& p = out.texturePaths;
				SKSE::log::debug("Preset mesh '{}': feature {}, tint {:.3f} {:.3f} {:.3f}, diffuse '{}'{}, normal '{}'{}, detail '{}', tint '{}', vcolor {}, flags {:016X}",
					a_shape->name.c_str(), mesh.material.feature, c.x, c.y, c.z, p[0], p[0].empty() ? " (engine)" : "", p[1],
					mesh.material.modelSpaceNormals ? " (msn)" : "", p[3], p[4], PackedSculptFlag(desc, 5), out.flags);
			}
			return out;
		}
	}

	struct ActorCapture::State
	{
		struct Node
		{
			RE::NiPointer<RE::NiAVObject> object;
			unsigned                      depth;
			bool                          face;
		};

		std::vector<Node>                   pending;
		std::unordered_set<RE::NiAVObject*> seen;
		std::vector<PresetMeshSnapshot>     meshes;
		std::size_t                         vertices{ 0 };
		std::size_t                         indices{ 0 };
	};

	ActorCapture::ActorCapture(RE::NiAVObject* a_model) : state(std::make_unique<State>())
	{
		if (!a_model || a_model->parent) {
			throw std::runtime_error("Independent character model unavailable");
		}
		state->pending.push_back({ RE::NiPointer<RE::NiAVObject>{ a_model }, 0, false });
	}

	ActorCapture::~ActorCapture() = default;
	std::vector<PresetMeshSnapshot> ActorCapture::Take() { return std::move(state->meshes); }

	bool ActorCapture::Step(std::string& a_error)
	{
		auto&                 s = *state;
		const TryRendererLock lock;
		if (!lock) {
			return false;
		}
		const auto deadline = std::chrono::steady_clock::now() + std::chrono::milliseconds(2);
		unsigned   visited = 0;
		unsigned   captured = 0;
		try {
			while (!s.pending.empty() && visited++ < 256 && captured < 8) {
				auto item = std::move(s.pending.back());
				s.pending.pop_back();
				const auto object = item.object.get();
				if (!object || (item.depth && object->GetAppCulled())) {
					continue;
				}
				if (item.depth > 128 || s.seen.size() > 20000 || !s.seen.insert(object).second) {
					throw std::runtime_error("Invalid preset scene hierarchy");
				}
				const bool face = item.face || netimmerse_cast<RE::BSFaceGenNiNode*>(object) != nullptr;
				if (const auto shape = object->AsTriShape()) {
					const auto shader = shape->GetGeometryRuntimeData().shaderProperty.get();
					const auto lighting = netimmerse_cast<RE::BSLightingShaderProperty*>(shader);
					const auto mat = lighting ? static_cast<RE::BSLightingShaderMaterialBase*>(lighting->material) : nullptr;
					if (ClassifySurface(shader != nullptr, mat != nullptr, mat ? mat->materialAlpha : 1.0f) == PresetSurface::kSkip) {
						continue;
					}
					auto mesh = snapshot(shape, face);
					s.vertices += mesh.count;
					s.indices += mesh.mesh.indices.size();
					if (s.vertices > 4000000 || s.indices > 12000000 || s.meshes.size() >= 512) {
						throw std::runtime_error("Preset scene geometry budget exceeded");
					}
					s.meshes.push_back(std::move(mesh));
					++captured;
				} else if (object->AsGeometry()) {
					throw std::runtime_error("Unsupported preset geometry: " + std::string(object->name.c_str()));
				}
				if (const auto node = object->AsNode()) {
					const auto first = s.pending.size();
					for (auto& child : node->GetChildren()) {
						if (child) {
							s.pending.push_back({ child, item.depth + 1, face });
						}
					}
					std::ranges::reverse(s.pending.begin() + first, s.pending.end());
				}
				if (std::chrono::steady_clock::now() >= deadline) {
					break;
				}
			}
			if (s.pending.empty()) {
				if (s.meshes.empty()) {
					throw std::runtime_error("Preview character has no renderable geometry");
				}
				SKSE::log::debug("Preset snapshot complete: {} meshes, {} vertices", s.meshes.size(), s.vertices);
				return true;
			}
		} catch (const std::exception& e) {
			a_error = e.what();
			return true;
		}
		return false;
	}
}
