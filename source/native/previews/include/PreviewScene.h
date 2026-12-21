#pragma once

#include <array>
#include <cstdint>
#include <filesystem>
#include <functional>
#include <memory>
#include <span>
#include <string>
#include <vector>

namespace openrm
{
	using Bytes = std::vector<std::uint8_t>;
	using ReadAsset = std::function<Bytes(const std::string&)>;
	using ReadDigest = std::function<std::uint64_t(const std::string&)>;

	inline constexpr std::uint64_t FNV_OFFSET = 14695981039346656037ull;
	inline constexpr std::uint64_t FNV_PRIME = 1099511628211ull;

	namespace detail
	{
		constexpr std::uint64_t fnv(std::uint64_t a_hash, std::uint64_t a_value) { return (a_hash ^ a_value) * FNV_PRIME; }
	}

	[[nodiscard]] std::uint64_t AssetDigest(std::span<const std::uint8_t> a_bytes);

	enum class PartKind : std::uint32_t
	{
		kMisc = 0,
		kFace = 1,
		kEyes = 2,
		kHair = 3,
		kBeard = 4,
		kScar = 5,
		kBrows = 6
	};

	struct Model
	{
		std::string                                      path;
		std::string                                      diffuse;
		std::vector<std::pair<std::string, std::string>> textureSwaps;
		bool                                             mannequin{ false };
	};

	enum class Variant : std::uint8_t
	{
		kOnly = 0,
		kMale = 1,
		kFemale = 2
	};

	struct Job
	{
		std::uint32_t      formID{ 0 };
		std::string        name;
		std::vector<Model> models;
		PartKind           kind{ PartKind::kHair };
		Variant            variant{ Variant::kOnly };
	};

	[[nodiscard]] inline std::uint64_t JobSlot(std::uint32_t a_id, Variant a_variant) { return (static_cast<std::uint64_t>(a_id) << 2) | static_cast<std::uint64_t>(a_variant); }
	[[nodiscard]] inline std::uint64_t JobSlot(const Job& a_job) { return JobSlot(a_job.formID, a_job.variant); }

	struct Vertex
	{
		float x;
		float y;
		float z;
		float nx;
		float ny;
		float nz;
		float u;
		float v;
		float r{ 1 };
		float g{ 1 };
		float b{ 1 };
		float a{ 1 };
	};

	struct Surface
	{
		std::vector<Vertex>          vertices;
		std::vector<std::uint16_t>   indices;
		std::shared_ptr<const Bytes> diffuse;
		bool                         mannequin{ false };
		float                        cutoff{ -1.0f };
		bool                         blend{ false };
	};

	struct Scene
	{
		std::vector<Surface>     surfaces;
		std::uint64_t            fingerprint{ FNV_OFFSET };
		PartKind                 kind{ PartKind::kHair };
		std::vector<std::string> missing;
	};

	inline constexpr char RENDERER_VERSION[] = "OpenRM head part renderer 10";
	Scene                 LoadScene(const Job& a_job, const ReadAsset& a_read, const ReadDigest& a_digest = {});

	struct Palette
	{
		float head[3]{ 0.8f, 0.8f, 0.8f };
		float hairTint[3]{ 0.15f, 0.15f, 0.15f };
		float background[3]{ 0.21f, 0.21f, 0.21f };

		[[nodiscard]] std::uint64_t Mix(std::uint64_t a_key) const;
	};

	class Renderer
	{
	public:
		explicit Renderer(bool a_software = false, Palette a_palette = {});
		~Renderer();
		Renderer(const Renderer&) = delete;
		Renderer& operator=(const Renderer&) = delete;
		bool      Save(const Scene& a_scene, const std::filesystem::path& a_path);

	private:
		struct Impl;

		// members
		std::unique_ptr<Impl> impl;
	};
}
