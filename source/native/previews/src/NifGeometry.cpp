#include "NifGeometry.h"

#include <cmath>
#include <sstream>
#include <string>
#include <vector>

namespace openrm::detail
{
	// nifly walks parents without a guard, a looped node graph hangs it
	bool has_parent_cycle(const nifly::NifFile& a_nif)
	{
		const auto                 count = a_nif.GetHeader().GetNumBlocks();
		std::vector<std::uint32_t> parent(count, nifly::NIF_NPOS);
		for (std::uint32_t i = 0; i < count; ++i) {
			const auto node = a_nif.GetHeader().GetBlock<nifly::NiNode>(i);
			if (!node) {
				continue;
			}
			for (const auto& child : node->childRefs) {
				if (child.index < count && parent[child.index] == nifly::NIF_NPOS) {
					parent[child.index] = i;
				}
			}
		}
		for (std::uint32_t i = 0; i < count; ++i) {
			auto current = i;
			for (std::uint32_t steps = 0; parent[current] != nifly::NIF_NPOS; ++steps) {
				if (steps >= count) {
					return true;
				}
				current = parent[current];
			}
		}
		return false;
	}

	bool load_nif(std::span<const std::uint8_t> a_bytes, nifly::NifFile& a_nif)
	{
		std::string        storage(reinterpret_cast<const char*>(a_bytes.data()), a_bytes.size());
		std::istringstream stream(storage, std::ios::binary);
		return a_nif.Load(stream) == 0 && !has_parent_cycle(a_nif);
	}

	bool is_hidden(nifly::NifFile& a_nif, nifly::NiShape* a_shape)
	{
		constexpr std::uint32_t HIDDEN = 1;
		bool                    hidden = (a_shape->flags & HIDDEN) != 0;
		for (auto parent = a_nif.GetParentNode(a_shape); parent; parent = a_nif.GetParentNode(parent)) {
			hidden |= (parent->flags & HIDDEN) != 0;
		}
		return hidden;
	}

	nifly::MatTransform skin_transform(nifly::NifFile& a_nif, nifly::NiShape* a_shape)
	{
		nifly::MatTransform transform = a_shape->transform;
		nifly::MatTransform skin;
		if (a_nif.CalcShapeTransformGlobalToSkin(a_shape, skin)) {
			return skin.InverseTransform();
		}
		for (auto parent = a_nif.GetParentNode(a_shape); parent; parent = a_nif.GetParentNode(parent)) {
			transform = parent->transform.ComposeTransforms(transform);
		}
		return transform;
	}

	bool read_vertices(nifly::NifFile& a_nif, nifly::NiShape* a_shape, const nifly::MatTransform& a_transform, std::vector<Vertex>& a_out)
	{
		const auto verts = a_nif.GetVertsForShape(a_shape);
		const auto normals = a_nif.GetNormalsForShape(a_shape);
		const auto uv = a_nif.GetUvsForShape(a_shape);
		a_out.clear();
		if (!verts) {
			return true;
		}
		a_out.reserve(verts->size());
		for (std::size_t i = 0; i < verts->size(); ++i) {
			const auto p = a_transform.ApplyTransform((*verts)[i]);
			const auto n = normals && i < normals->size() ? a_transform.ApplyTransformToDir((*normals)[i]) : nifly::Vector3(0, 0, 0);
			const auto t = uv && i < uv->size() ? (*uv)[i] : nifly::Vector2(0, 0);
			if (!std::isfinite(p.x) || !std::isfinite(p.y) || !std::isfinite(p.z)) {
				return false;
			}
			a_out.push_back(Vertex{ p.x, p.y, p.z, n.x, n.y, n.z, t.u, t.v });
		}
		return true;
	}

	bool needs_face_normals(nifly::NifFile& a_nif, nifly::NiShape* a_shape)
	{
		const auto verts = a_nif.GetVertsForShape(a_shape);
		const auto normals = a_nif.GetNormalsForShape(a_shape);
		return !normals || !verts || normals->size() != verts->size();
	}
}
