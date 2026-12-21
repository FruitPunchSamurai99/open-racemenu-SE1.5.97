#pragma once

#include "Thumbnail.h"

#include <Windows.h>
#include <filesystem>
#include <fstream>

namespace openrm::cache
{
	// don't rename files inside MO2's VFS
	[[nodiscard]] inline bool Write(const std::filesystem::path& a_path, std::span<const std::uint8_t> a_dds)
	{
		if (!thumbnail::Valid(a_dds)) {
			return false;
		}
		std::filesystem::create_directories(a_path.parent_path());
		const auto file = CreateFileW(a_path.c_str(), GENERIC_WRITE, FILE_SHARE_READ, nullptr,
			CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
		if (file == INVALID_HANDLE_VALUE) {
			return false;
		}
		DWORD      written = 0;
		const bool complete = WriteFile(file, a_dds.data(), static_cast<DWORD>(a_dds.size()), &written, nullptr) &&
		                      written == a_dds.size() && FlushFileBuffers(file);
		const bool closed = CloseHandle(file) != 0;
		return complete && closed;
	}

	[[nodiscard]] inline bool Valid(const std::filesystem::path& a_path)
	{
		std::ifstream in(a_path, std::ios::binary | std::ios::ate);
		if (in.tellg() != thumbnail::FILE_BYTES) {
			return false;
		}
		in.seekg(0);
		thumbnail::Bytes data(thumbnail::FILE_BYTES);
		in.read(reinterpret_cast<char*>(data.data()), data.size());
		return in && thumbnail::Valid(data);
	}
}
