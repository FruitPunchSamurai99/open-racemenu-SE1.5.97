#pragma once

#include <cstdint>

namespace RE
{
	class IMessageBoxCallback;
}

namespace openrm::compat
{
	// takes a C callback, not an IMessageBoxCallback
	using MessageBoxAnswer = void (*)(std::uint8_t);
	using CreateMessageBox = bool (*)(const char*, MessageBoxAnswer, std::uint8_t,
		std::int32_t, std::int32_t, ...);
	inline constexpr std::uint64_t MESSAGE_BOX_ID = 52269;

	// sorted by offset, not ID
	template <class Entries>
	[[nodiscard]] std::uintptr_t MessageBoxOffset(const Entries& a_entries)
	{
		for (const auto& entry : a_entries) {
			if (entry.id == MESSAGE_BOX_ID) {
				return entry.offset;
			}
		}
		return 0;
	}

	[[nodiscard]] bool MessageBoxAvailable();
	void               ClearMessageBoxes();
	bool               ShowMessageBox(const char* a_message, RE::IMessageBoxCallback* a_callback,
		const char* a_yes, const char* a_no);

	namespace detail
	{
		bool create_message_box(CreateMessageBox a_create, const char* a_text,
			MessageBoxAnswer a_answer, std::uint8_t a_offset, const char* a_yes, const char* a_no);
	}
}
