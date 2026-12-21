#pragma once

#include "PreviewScene.h"

#include <array>
#include <filesystem>
#include <memory>
#include <vector>

namespace openrm::paint
{
	enum class Region : std::uint8_t
	{
		kBody,
		kHands,
		kFeet,
		kHead
	};

	[[nodiscard]] inline const char* MeshPath(Region a_region, bool a_female)
	{
		static constexpr std::array<std::array<const char*, 2>, 4> PATHS{ {
			{ "meshes\\actors\\character\\character assets\\malebody_1.nif", "meshes\\actors\\character\\character assets\\femalebody_1.nif" },
			{ "meshes\\actors\\character\\character assets\\malehands_1.nif", "meshes\\actors\\character\\character assets\\femalehands_1.nif" },
			{ "meshes\\actors\\character\\character assets\\malefeet_1.nif", "meshes\\actors\\character\\character assets\\femalefeet_1.nif" },
			{ "meshes\\actors\\character\\character assets\\malehead.nif", "meshes\\actors\\character\\character assets\\femalehead.nif" },
		} };
		return PATHS[static_cast<std::size_t>(a_region)][a_female ? 1 : 0];
	}

	struct Pixels
	{
		std::size_t               width{ 0 };
		std::size_t               height{ 0 };
		std::vector<std::uint8_t> rgba;
	};

	struct MeshPart
	{
		std::vector<Vertex>        vertices;
		std::vector<std::uint32_t> indices;
		bool                       painted{ false };
	};

	struct Mesh
	{
		std::vector<MeshPart> parts;
		std::uint64_t         digest{ 0 };
	};

	[[nodiscard]] bool LoadMesh(const Bytes& a_nif, Mesh& a_mesh);

	class Renderer
	{
	public:
		explicit Renderer(Palette a_palette);
		~Renderer();
		Renderer(const Renderer&) = delete;
		Renderer& operator=(const Renderer&) = delete;
		bool      Save(const Mesh& a_mesh, const Pixels& a_paint, Region a_region, const std::filesystem::path& a_path);

	private:
		struct Impl;

		// members
		std::unique_ptr<Impl> impl;
	};
}
