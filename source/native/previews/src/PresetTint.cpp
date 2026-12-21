#include "PresetTint.h"
#include "CDXPreview.h"
#include "PresetSceneCache.h"
#include "PresetSize.h"
#include "TextUtil.h"

#include <DirectXTex.h>
#include <algorithm>
#include <array>
#include <cmath>

namespace openrm::presets
{
	namespace
	{
		constexpr std::size_t SIZE = FACE_TINT_SIZE;
		constexpr std::size_t MASK_CACHE_ENTRIES = 64;
		constexpr std::size_t MASK_CACHE_BYTES = 128ull * 1024 * 1024;

		std::array<float, 3> to_array(const openrm::text::RGB& a_color) { return { a_color.red, a_color.green, a_color.blue }; }
		void                 checked(HRESULT a_result, std::string_view a_stage) { openrm::cdx::Checked(a_result, std::format("Could not {}", a_stage)); }
	}

	struct TintRenderer::State
	{
		struct Mask
		{
			std::vector<std::uint8_t> coverage;
		};

		SceneCache<Mask> masks{ MASK_CACHE_ENTRIES, MASK_CACHE_BYTES };
	};

	TintRenderer::TintRenderer() = default;
	TintRenderer::~TintRenderer() = default;
	void TintRenderer::Clear() { state.reset(); }

	bool TintRenderer::Prepare(const Document& a_document, const ReadAsset& a_read, const std::filesystem::path& a_output, std::string& a_error, std::vector<std::string>* a_missing, const std::function<bool()>& a_current)
	{
		a_error.clear();
		if (a_missing) {
			a_missing->clear();
		}
		try {
			if (!state) {
				state = std::make_unique<State>();
			}
			std::array<float, 3> skin{ 0.5f, 0.5f, 0.5f };
			if (const auto tone = a_document.SkinTone()) {
				skin = to_array(openrm::text::unpack_rgb(*tone));
			}
			std::vector<float> target(SIZE * SIZE * 3);
			for (std::size_t i = 0; i < SIZE * SIZE; ++i) {
				std::ranges::copy(skin, target.begin() + i * 3);
			}
			for (auto& tint : a_document.tints) {
				if (a_current && !a_current()) {
					return false;
				}
				if (tint.index == 0 || (tint.color >> 24) == 0) {
					continue;
				}
				if (tint.texture.empty()) {
					if (a_missing) {
						a_missing->push_back("Unnamed face tint");
					}
					continue;
				}
				const auto path = openrm::text::asset_path(tint.texture, "textures\\");
				auto       key = openrm::text::to_lower(path);
				auto       mask = state->masks.Find(key);
				if (!mask) {
					auto bytes = a_read(path);
					if (bytes.empty()) {
						if (a_missing) {
							a_missing->push_back(path);
						}
						continue;
					}
					const auto           stage = "read face tint " + path;
					constexpr auto       FLAGS = DirectX::DDS_FLAGS(DirectX::DDS_FLAGS_FORCE_RGB | DirectX::DDS_FLAGS_NO_16BPP |
																	DirectX::DDS_FLAGS_EXPAND_LUMINANCE | DirectX::DDS_FLAGS_IGNORE_MIPS);
					DirectX::TexMetadata metadata{};
					checked(DirectX::GetMetadataFromDDSMemory(bytes.data(), bytes.size(), FLAGS, metadata), stage);
					if (metadata.dimension != DirectX::TEX_DIMENSION_TEXTURE2D || metadata.arraySize != 1 || metadata.IsCubemap() ||
						metadata.width > 8192 || metadata.height > 8192) {
						throw std::runtime_error("Unsupported face tint dimensions: " + path);
					}
					DirectX::ScratchImage decoded;
					checked(DirectX::LoadFromDDSMemory(bytes.data(), bytes.size(), FLAGS, &metadata, decoded), stage);
					auto                  image = decoded.GetImage(0, 0, 0);
					DirectX::ScratchImage rgba;
					DirectX::ScratchImage resized;
					if (DirectX::IsCompressed(image->format)) {
						checked(DirectX::Decompress(*image, DXGI_FORMAT_R8G8B8A8_UNORM, rgba), "decode face tint " + path);
						image = rgba.GetImage(0, 0, 0);
					} else if (image->format != DXGI_FORMAT_R8G8B8A8_UNORM) {
						checked(DirectX::Convert(*image, DXGI_FORMAT_R8G8B8A8_UNORM, DirectX::TEX_FILTER_DEFAULT, DirectX::TEX_THRESHOLD_DEFAULT, rgba), "convert face tint " + path);
						image = rgba.GetImage(0, 0, 0);
					}
					if (image->width != SIZE || image->height != SIZE) {
						checked(DirectX::Resize(*image, SIZE, SIZE, DirectX::TEX_FILTER_LINEAR | DirectX::TEX_FILTER_FORCE_NON_WIC, resized), "resize face tint " + path);
						image = resized.GetImage(0, 0, 0);
					}
					// ISAlphaBlend uses the red channel
					mask = std::make_shared<State::Mask>();
					mask->coverage.resize(SIZE * SIZE);
					for (std::size_t y = 0; y < SIZE; ++y) {
						const auto row = image->pixels + y * image->rowPitch;
						for (std::size_t x = 0; x < SIZE; ++x) {
							mask->coverage[y * SIZE + x] = row[x * 4];
						}
					}
					state->masks.Put(std::move(key), mask, mask->coverage.size());
				}
				const auto  color = to_array(openrm::text::unpack_rgb(tint.color));
				const float alpha = (tint.color >> 24) / 255.0f;
				for (std::size_t i = 0; i < SIZE * SIZE; ++i) {
					const float a = mask->coverage[i] / 255.0f * alpha;
					if (a <= 0.0f) {
						continue;
					}
					const auto pixel = &target[i * 3];
					for (int c = 0; c < 3; ++c) {
						pixel[c] = color[c] * a + pixel[c] * (1.0f - a);
					}
				}
			}
			if (a_current && !a_current()) {
				return false;
			}
			DirectX::ScratchImage result;
			checked(result.Initialize2D(DXGI_FORMAT_R8G8B8A8_UNORM, SIZE, SIZE, 1, 1), "create face tint");
			const auto out = result.GetImage(0, 0, 0);
			for (std::size_t y = 0; y < SIZE; ++y) {
				const auto row = out->pixels + y * out->rowPitch;
				for (std::size_t x = 0; x < SIZE; ++x) {
					const auto pixel = &target[(y * SIZE + x) * 3];
					for (int c = 0; c < 3; ++c) {
						row[x * 4 + c] = static_cast<std::uint8_t>(std::lround(std::clamp(pixel[c], 0.0f, 1.0f) * 255.0f));
					}
					row[x * 4 + 3] = 255;
				}
			}
			std::filesystem::create_directories(a_output.parent_path());
			checked(DirectX::SaveToDDSFile(*out, DirectX::DDS_FLAGS_NONE, a_output.c_str()), "save face tint " + a_output.string());
			return true;
		} catch (const std::exception& e) {
			a_error = e.what();
			Clear();
			return false;
		}
	}
}
