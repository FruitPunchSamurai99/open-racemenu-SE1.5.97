#pragma once

#include <array>
#include <cstdint>
#include <format>
#include <span>
#include <stdexcept>
#include <string>
#include <vector>

namespace openrm::thumbnail
{
	using Bytes = std::vector<std::uint8_t>;

	namespace detail
	{
		inline void put_u32(Bytes& a_bytes, std::uint32_t a_value)
		{
			for (int i = 0; i < 4; ++i) {
				a_bytes.push_back(static_cast<std::uint8_t>((a_value >> (i * 8)) & 255));
			}
		}
	}

	inline constexpr unsigned                      SIZE = 192;
	inline constexpr unsigned                      PAYLOAD_BYTES = (SIZE / 4) * (SIZE / 4) * 16;
	inline constexpr std::array<std::uint32_t, 37> HEADER{
		0x20534444,                                     // "DDS "
		124, 0x81007, SIZE, SIZE, PAYLOAD_BYTES, 0, 1,  // size, flags, height, width, linear size, depth, mips
		0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,                // reserved
		32, 4, 0x30315844, 0, 0, 0, 0, 0,               // pixel format: size, FOURCC, "DX10", unused bit counts / masks
		0x1000, 0, 0, 0, 0,                             // caps: texture; caps2..4, reserved
		98, 3, 0, 1, 1                                  // BC7_UNORM, 2D texture, misc, array size, straight alpha
	};
	inline constexpr unsigned HEADER_BYTES = static_cast<unsigned>(HEADER.size() * sizeof(std::uint32_t));
	inline constexpr unsigned FILE_BYTES = HEADER_BYTES + PAYLOAD_BYTES;
	static_assert(HEADER_BYTES == 148);

	[[nodiscard]] inline bool Valid(std::span<const std::uint8_t> a_data)
	{
		if (a_data.size() != FILE_BYTES) {
			return false;
		}
		for (std::size_t i = 0; i < HEADER.size(); ++i) {
			const auto p = a_data.data() + i * 4;
			const auto word = static_cast<std::uint32_t>(p[0]) | (static_cast<std::uint32_t>(p[1]) << 8) | (static_cast<std::uint32_t>(p[2]) << 16) | (static_cast<std::uint32_t>(p[3]) << 24);
			if (word != HEADER[i]) {
				return false;
			}
		}
		return true;
	}

	[[nodiscard]] inline std::string FileStem(std::uint64_t a_key) { return std::format("{:016x}", a_key); }
}

namespace openrm
{
	enum class ImageStatus : std::int8_t
	{
		kFailed = -1,
		kPending = 0,
		kReady = 1
	};
}
